//! `Ratatui::ImageData.fit`: makes an image fit a size and a byte limit.
//!
//! The sizing and the order of the encoding attempts follow Pi's
//! packages/coding-agent/src/utils/image-resize-core.ts and exif-orientation.ts
//! (https://github.com/earendil-works/pi, MIT License, Copyright (c) 2026
//! Earendil Inc.).
//!
//! The bytes come from outside, so their header is held against the limits before
//! anything is decoded. All of the work runs without the GVL, on a copy of the
//! input, one attempt at a time so that interrupts are seen between attempts.

use std::borrow::Cow;
use std::io::Cursor;
use std::panic::{self, AssertUnwindSafe};

use image::codecs::jpeg::JpegEncoder;
use image::codecs::png::{CompressionType, FilterType as PngFilter, PngEncoder};
use image::imageops::FilterType;
use image::metadata::Orientation;
use image::{DynamicImage, ImageDecoder, ImageFormat, ImageReader, Limits};
use magnus::{
    method,
    prelude::*,
    scan_args::{get_kwargs, scan_args},
    Error, ExceptionClass, RClass, RHash, RModule, RString, Ruby, Value,
};

use crate::events::without_gvl;

const MAX_PIXELS: u64 = 150_000_000;
const MAX_DECODED_BYTES: u64 = 512 * 1024 * 1024;
/// A JPEG in several scans is decoded into coefficients held besides its pixels.
const MAX_SCANNED_BYTES: u64 = 1024 * 1024 * 1024;
const FIRST_JPEG_QUALITY: u8 = 80;
const LOWER_JPEG_QUALITIES: [u8; 4] = [85, 70, 55, 40];

/// The limits a result has to meet.
#[derive(Clone, Copy)]
struct Bounds {
    max_width: u32,
    max_height: u32,
    max_bytes: u64,
}

impl Bounds {
    fn holds_size(&self, width: u32, height: u32) -> bool {
        width <= self.max_width && height <= self.max_height
    }

    /// Whether the base64 form of `data` is shorter than the limit.
    fn holds_bytes(&self, data: &[u8]) -> bool {
        (data.len() as u64).div_ceil(3) * 4 < self.max_bytes
    }

    /// The size Pi aims for: the width limit first, then the height limit.
    fn target(&self, width: u32, height: u32) -> (u32, u32) {
        let (mut wide, mut high) = (f64::from(width), f64::from(height));
        let (max_wide, max_high) = (f64::from(self.max_width), f64::from(self.max_height));
        if wide > max_wide {
            high = (high * max_wide / wide).round();
            wide = max_wide;
        }
        if high > max_high {
            wide = (wide * max_high / high).round();
            high = max_high;
        }
        (wide.max(1.0) as u32, high.max(1.0) as u32)
    }
}

/// The MIME types the caller can use; None for any.
struct Formats(Option<Vec<String>>);

impl Formats {
    fn accepts(&self, mime_type: &str) -> bool {
        self.0.as_ref().is_none_or(|listed| listed.iter().any(|entry| entry == mime_type))
    }
}

#[derive(Clone, Copy)]
enum Encoding {
    Png,
    Jpeg(u8),
}

impl Encoding {
    fn mime_type(self) -> &'static str {
        match self {
            Self::Png => "image/png",
            Self::Jpeg(_) => "image/jpeg",
        }
    }

    fn encode(self, picture: &DynamicImage) -> Result<Vec<u8>, String> {
        let mut data = Vec::new();
        match self {
            Self::Png => picture.write_with_encoder(PngEncoder::new_with_quality(
                &mut data,
                CompressionType::Default,
                PngFilter::Adaptive,
            )),
            // The encoder drops transparency, which JPEG cannot hold.
            Self::Jpeg(quality) => {
                picture.write_with_encoder(JpegEncoder::new_with_quality(&mut data, quality))
            }
        }
        .map_err(|error| format!("cannot encode the image: {error}"))?;
        Ok(data)
    }
}

/// A decoded image. `width` and `height` are its size as it is meant to be seen,
/// with `orientation` still to be applied to `picture`.
struct Source {
    picture: DynamicImage,
    orientation: Orientation,
    mime_type: &'static str,
    width: u32,
    height: u32,
}

impl Source {
    /// The picture as it is meant to be seen, at `width` x `height`.
    fn sized(&self, width: u32, height: u32) -> Cow<'_, DynamicImage> {
        // Turning after resizing keeps the second full size picture out of memory.
        let (width, height) =
            if turns_sideways(self.orientation) { (height, width) } else { (width, height) };
        let resized = if (width, height) == (self.picture.width(), self.picture.height()) {
            Cow::Borrowed(&self.picture)
        } else {
            Cow::Owned(resize(&self.picture, width, height))
        };
        if self.orientation == Orientation::NoTransforms {
            return resized;
        }
        let mut turned = resized.into_owned();
        turned.apply_orientation(self.orientation);
        Cow::Owned(turned)
    }
}

fn turns_sideways(orientation: Orientation) -> bool {
    matches!(
        orientation,
        Orientation::Rotate90
            | Orientation::Rotate270
            | Orientation::Rotate90FlipH
            | Orientation::Rotate270FlipH
    )
}

/// Lanczos3, after a box filter down to twice the target for a much larger
/// picture, which spares most of the memory and time Lanczos3 would take on it.
fn resize(picture: &DynamicImage, width: u32, height: u32) -> DynamicImage {
    let (boxed_width, boxed_height) = (
        picture.width().min(width.saturating_mul(2)),
        picture.height().min(height.saturating_mul(2)),
    );
    if (boxed_width, boxed_height) == (picture.width(), picture.height()) {
        picture.resize_exact(width, height, FilterType::Lanczos3)
    } else {
        picture.thumbnail_exact(boxed_width, boxed_height).resize_exact(
            width,
            height,
            FilterType::Lanczos3,
        )
    }
}

/// What the markers of a JPEG say that its decoder does not tell beforehand.
struct JpegMarkers {
    /// What the decoder holds of the whole picture besides its pixels when it
    /// comes in several scans: a coefficient for each sample of every colour
    /// plane, of two bytes if progressive and four if not. 0 for a single scan.
    coefficient_bytes: u64,
    /// Whether an end of image marker follows the first scan.
    ended: bool,
}

impl JpegMarkers {
    fn read(bytes: &[u8]) -> Self {
        let mut found = Self { coefficient_bytes: 0, ended: false };
        // The frame header: whether it is progressive, its planes and samples.
        let (mut progressive, mut planes, mut samples) = (false, 0, 0);
        // Past the start of image marker.
        let mut at = 2;
        while at + 1 < bytes.len() {
            let marker = bytes[at + 1];
            // Decoders skip stray bytes between segments, so they are skipped here.
            if bytes[at] != 0xff || marker == 0xff || marker == 0x00 {
                at += 1;
                continue;
            }
            match marker {
                // These markers have no length.
                0x01 | 0xd0..=0xd8 => at += 2,
                0xd9 => break,
                0xda => {
                    let scanned = bytes.get(at + 4).copied().unwrap_or(0);
                    found.coefficient_bytes = if progressive {
                        samples * 2
                    } else if scanned < planes {
                        samples * 4
                    } else {
                        0
                    };
                    // Scan data never holds this pair, so it is the real end.
                    found.ended = bytes[at..].windows(2).any(|pair| pair == [0xff, 0xd9]);
                    break;
                }
                _ => {
                    let Some(&[high, low]) = bytes.get(at + 2..at + 4) else { break };
                    let end = at + 2 + usize::from(u16::from_be_bytes([high, low]));
                    // Start of frame: C4, C8 and CC in that range are other things.
                    if matches!(marker, 0xc0..=0xcf) && !matches!(marker, 0xc4 | 0xc8 | 0xcc) {
                        let header = bytes.get(at + 4..end).unwrap_or_default();
                        progressive = matches!(marker, 0xc2 | 0xc6 | 0xca | 0xce);
                        planes = header.get(5).copied().unwrap_or(0);
                        samples = frame_samples(header);
                    }
                    at = end;
                }
            }
        }
        found
    }
}

/// The samples in all colour planes that a JPEG frame header describes.
fn frame_samples(header: &[u8]) -> u64 {
    let [_, high_y, low_y, high_x, low_x, _, components @ ..] = header else { return 0 };
    let height = u64::from(u16::from_be_bytes([*high_y, *low_y]));
    let width = u64::from(u16::from_be_bytes([*high_x, *low_x]));
    let (components, _) = components.as_chunks::<3>();
    let factors =
        components.iter().map(|&[_, factor, _]| (u64::from(factor >> 4), u64::from(factor & 0x0f)));
    let most_across = factors.clone().map(|(across, _)| across).max().unwrap_or(0).max(1);
    let most_down = factors.clone().map(|(_, down)| down).max().unwrap_or(0).max(1);
    factors
        .map(|(across, down)| {
            (width * across).div_ceil(most_across) * (height * down).div_ceil(most_down)
        })
        .sum()
}

fn cannot_decode(error: impl std::fmt::Display) -> String {
    format!("cannot decode the image: {error}")
}

/// Decodes `bytes`, once their header has passed every limit, into 8 bit pixels.
fn decode(bytes: &[u8]) -> Result<Source, String> {
    let unsupported = || "unsupported image format".to_string();
    let format = image::guess_format(bytes).map_err(|_| unsupported())?;
    let mime_type = match format {
        ImageFormat::Png => "image/png",
        ImageFormat::Jpeg => "image/jpeg",
        ImageFormat::Gif => "image/gif",
        ImageFormat::WebP => "image/webp",
        ImageFormat::Bmp => "image/bmp",
        _ => return Err(unsupported()),
    };
    let jpeg = (format == ImageFormat::Jpeg).then(|| JpegMarkers::read(bytes));
    // The decoder would fill in what is missing without a word.
    if jpeg.as_ref().is_some_and(|markers| !markers.ended) {
        return Err(cannot_decode("truncated JPEG, no end of image marker"));
    }

    let mut limits = Limits::default();
    limits.max_alloc = Some(MAX_DECODED_BYTES);
    let mut reader = ImageReader::with_format(Cursor::new(bytes), format);
    reader.limits(limits);
    let mut decoder = reader.into_decoder().map_err(cannot_decode)?;
    let (width, height) = decoder.dimensions();
    let coefficient_bytes = jpeg.map_or(0, |markers| markers.coefficient_bytes);
    check_size(width, height, decoder.total_bytes(), coefficient_bytes)?;

    // As Pi: PNG EXIF is not looked at, and EXIF that cannot be read leaves the
    // picture as it is stored.
    let orientation = match format {
        ImageFormat::Jpeg => decoder.orientation().ok(),
        // Pi takes a WebP's EXIF with or without the "Exif\0\0" of a JPEG in front.
        ImageFormat::WebP => decoder.exif_metadata().ok().flatten().and_then(|exif| {
            Orientation::from_exif_chunk(exif.strip_prefix(b"Exif\0\0").unwrap_or(&exif))
        }),
        _ => None,
    }
    .unwrap_or(Orientation::NoTransforms);
    let picture = DynamicImage::from_decoder(decoder).map_err(cannot_decode)?;
    // Pi works on 8 bit pixels: deeper and grey pictures become RGB or RGBA.
    let picture = if picture.color().has_alpha() {
        DynamicImage::ImageRgba8(picture.into_rgba8())
    } else {
        DynamicImage::ImageRgb8(picture.into_rgb8())
    };
    let (width, height) =
        if turns_sideways(orientation) { (height, width) } else { (width, height) };
    Ok(Source { picture, orientation, mime_type, width, height })
}

fn check_size(
    width: u32,
    height: u32,
    decoded_bytes: u64,
    coefficient_bytes: u64,
) -> Result<(), String> {
    let pixels = u64::from(width) * u64::from(height);
    let reason = if pixels == 0 {
        "has no pixels"
    } else if pixels > MAX_PIXELS {
        "is more than the limit of 150 megapixels"
    } else if decoded_bytes > MAX_DECODED_BYTES {
        "needs more than 512 MiB to decode"
    } else if coefficient_bytes > 0
        && decoded_bytes.saturating_add(coefficient_bytes) > MAX_SCANNED_BYTES
    {
        "is a JPEG in several scans that needs more than 1 GB to decode"
    } else {
        return Ok(());
    };
    Err(format!("the image of {width}x{height} {reason}"))
}

/// A picture as it was encoded.
struct Encoded {
    data: Vec<u8>,
    mime_type: &'static str,
    width: u32,
    height: u32,
}

/// One call of `fit`: the interpreter and the class of its errors.
struct Call<'a> {
    ruby: &'a Ruby,
    error: ExceptionClass,
}

impl Call<'_> {
    fn failure(&self, reason: impl Into<String>) -> Error {
        Error::new(self.error, reason.into())
    }

    /// Runs one step of the work without the GVL, once Ruby has had the chance to
    /// raise an interrupt. A panic in the image libraries counts as a failure.
    fn step<T>(&self, mut work: impl FnMut() -> Result<T, String> + Send) -> Result<T, Error> {
        loop {
            self.ruby.thread_check_ints()?;
            match without_gvl(|| panic::catch_unwind(AssertUnwindSafe(&mut work))) {
                Some(Ok(result)) => return result.map_err(|reason| self.failure(reason)),
                Some(Err(_)) => return Err(self.failure(cannot_decode("the decoder failed"))),
                // An interrupt arrived before the step began.
                None => {}
            }
        }
    }

    /// The smallest acceptable encoding of `source`, trying at each size PNG and
    /// JPEG, then lower JPEG qualities, then three quarters of the size.
    fn search(&self, source: &Source, bounds: Bounds, formats: &Formats) -> Result<Encoded, Error> {
        let png = formats.accepts(Encoding::Png.mime_type());
        let jpeg = formats.accepts(Encoding::Jpeg(FIRST_JPEG_QUALITY).mime_type());
        let (mut width, mut height) = bounds.target(source.width, source.height);
        loop {
            let picture = self.step(|| Ok(source.sized(width, height)))?;
            let mut first = Vec::with_capacity(2);
            let tried = [(png, Encoding::Png), (jpeg, Encoding::Jpeg(FIRST_JPEG_QUALITY))];
            for (_, encoding) in tried.into_iter().filter(|(wanted, _)| *wanted) {
                first.push((encoding, self.step(|| encoding.encode(&picture))?));
            }
            // The sort is stable, so PNG stays ahead of a JPEG of the same size.
            first.sort_by_key(|(_, data)| data.len());
            if let Some((encoding, data)) =
                first.into_iter().find(|(_, data)| bounds.holds_bytes(data))
            {
                return Ok(Encoded { data, mime_type: encoding.mime_type(), width, height });
            }
            for quality in LOWER_JPEG_QUALITIES.into_iter().filter(|_| jpeg) {
                let encoding = Encoding::Jpeg(quality);
                let data = self.step(|| encoding.encode(&picture))?;
                if bounds.holds_bytes(&data) {
                    return Ok(Encoded { data, mime_type: encoding.mime_type(), width, height });
                }
            }
            if (width, height) == (1, 1) {
                return Err(self.failure(format!(
                    "cannot make the image smaller than max_bytes {}",
                    bounds.max_bytes
                )));
            }
            width = three_quarters(width);
            height = three_quarters(height);
        }
    }
}

fn three_quarters(side: u32) -> u32 {
    (u64::from(side) * 3 / 4).max(1) as u32
}

fn fit(ruby: &Ruby, class: RClass, args: &[Value]) -> Result<Value, Error> {
    let args = scan_args::<(RString,), (), (), (), RHash, ()>(args)?;
    let keywords = get_kwargs::<_, (i64, i64, i64), (Option<Option<Vec<String>>>,), ()>(
        args.keywords,
        &["max_width", "max_height", "max_bytes"],
        &["formats"],
    )?;
    let (max_width, max_height, max_bytes) = keywords.required;
    if max_width < 1 || max_height < 1 || max_bytes < 1 {
        return Err(Error::new(
            ruby.exception_arg_error(),
            "max_width, max_height and max_bytes must be at least 1",
        ));
    }
    let bounds = Bounds {
        max_width: u32::try_from(max_width).unwrap_or(u32::MAX),
        max_height: u32::try_from(max_height).unwrap_or(u32::MAX),
        max_bytes: max_bytes.unsigned_abs(),
    };
    let formats = Formats(keywords.optional.0.flatten());
    let call = Call { ruby, error: class.const_get("Error")? };
    // SAFETY: no Ruby code runs between borrowing the String's bytes and copying
    // them, so nothing can change or free them meanwhile. The work below uses only
    // the copy.
    let bytes = unsafe { args.required.0.as_slice() }.to_vec();

    let source = call.step(|| decode(&bytes))?;
    let original = (source.width, source.height);
    let answer = |data: &[u8], mime_type: &str, size: (u32, u32), resized: bool| {
        let data = ruby.str_from_slice(data);
        class.funcall("new", (data, mime_type, size.0, size.1, original.0, original.1, resized))
    };
    let within = bounds.holds_size(source.width, source.height);
    if within && formats.accepts(source.mime_type) && bounds.holds_bytes(&bytes) {
        return answer(&bytes, source.mime_type, original, false);
    }
    let png = formats.accepts(Encoding::Png.mime_type());
    if !png && !formats.accepts(Encoding::Jpeg(FIRST_JPEG_QUALITY).mime_type()) {
        return Err(call.failure(format!(
            "none of the formats {:?} can be written",
            formats.0.unwrap_or_default()
        )));
    }
    // As Pi does for a BMP: a format the caller cannot use is first written as it
    // is, at its own size.
    if within && !formats.accepts(source.mime_type) {
        let encoding = if png { Encoding::Png } else { Encoding::Jpeg(FIRST_JPEG_QUALITY) };
        let data = call.step(|| encoding.encode(&source.sized(source.width, source.height)))?;
        if bounds.holds_bytes(&data) {
            return answer(&data, encoding.mime_type(), original, false);
        }
    }
    let found = call.search(&source, bounds, &formats)?;
    answer(&found.data, found.mime_type, (found.width, found.height), true)
}

pub fn init(ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    // lib/ratatui.rb defines the class before it loads the extension.
    let class: RClass = module.const_get("ImageData")?;
    class.define_error("Error", ruby.exception_standard_error())?;
    class.define_singleton_method("fit", method!(fit, -1))?;
    Ok(())
}
