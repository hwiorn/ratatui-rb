# frozen_string_literal: true

require "spec_helper"
require "rbconfig"
require "tempfile"
require "zlib"

# Image files built here from their format definitions, so these specs need no
# binary fixtures and no downloads. Every one is seeded or has fixed content.
module ImageFixtures
  module_function

  # rows are binary Strings of RGB pixels, or of RGBA pixels with alpha.
  def png(rows, alpha: false, compression: Zlib::DEFAULT_COMPRESSION)
    width = rows.first.bytesize / (alpha ? 4 : 3)
    header = [width, rows.size, 8, alpha ? 6 : 2, 0, 0, 0].pack("NNC5")
    pixels = rows.map { |row| "\0".b + row }.join
    png_file(header, Zlib::Deflate.deflate(pixels, compression))
  end

  def png_file(header, data)
    "\x89PNG\r\n\x1a\n".b + png_chunk("IHDR", header) + png_chunk("IDAT", data) + png_chunk("IEND", "".b)
  end

  def png_chunk(type, data)
    [data.bytesize].pack("N") + type.b + data + [Zlib.crc32(type.b + data)].pack("N")
  end

  # A PNG of one colour in any depth and colour type; pixel is its bytes.
  def raw_png(width, height, depth:, color:, pixel:)
    header = [width, height, depth, color, 0, 0, 0].pack("NNC5")
    png_file(header, Zlib::Deflate.deflate(("\0".b + (pixel * width)) * height))
  end

  # A few bytes of pixel data behind a header that claims width x height, of 8 bit
  # RGB unless another depth and colour type are given.
  def claimed_png(width, height, depth: 8, color: 2)
    png_file([width, height, depth, color, 0, 0, 0].pack("NNC5"), Zlib::Deflate.deflate("\0".b * 64))
  end

  def flat(width, height, rgb = [220, 30, 30])
    [rgb.pack("C*") * width] * height
  end

  def noise(width, height)
    random = Random.new(1)
    Array.new(height) { random.bytes(width * 3) }
  end

  # An uncompressed 24 bit BMP.
  def bmp(rows)
    width = rows.first.bytesize / 3
    padding = "\0".b * (-width * 3 % 4)
    pixels = rows.reverse.map do |row|
      row.unpack("C*").each_slice(3).flat_map(&:reverse).pack("C*") + padding
    end.join
    info = [40, width, rows.size, 1, 24, 0, pixels.bytesize, 2835, 2835, 0, 0].pack("Vl<l<vvVVl<l<VV")
    "BM".b + [54 + pixels.bytesize, 0, 54].pack("VVV") + info + pixels
  end

  # A one colour GIF. A clear code before every second pixel keeps each LZW code
  # 3 bits wide. frame is the size its one picture claims, when not the canvas's.
  def gif(width, height, frame: [width, height])
    clear = 4
    stop = 5
    codes = Array.new(width * height, 1).each_slice(2).flat_map { |pair| [clear, *pair] } << stop
    data = [codes.map { |code| format("%03b", code).reverse }.join].pack("b*")
    blocks = data.bytes.each_slice(255).map { |block| [block.size, *block].pack("C*") }.join
    "GIF89a".b + [width, height, 0x80, 0, 0].pack("vvC3") + [0, 0, 0, 30, 30, 220].pack("C6") +
      ",".b + [0, 0, *frame, 0, 2].pack("v4C2") + blocks + "\0;".b
  end

  # A one colour lossless WebP: with one symbol per prefix code, pixels take no
  # bits. With an orientation it carries EXIF in the extended format.
  def webp(width, height, orientation: nil, exif_prefix: "")
    chunks = webp_chunk("VP8L", vp8l(width, height))
    if orientation
      canvas = [width - 1, height - 1].map { |size| [size].pack("V").byteslice(0, 3) }.join
      chunks = webp_chunk("VP8X", [8, 0, 0, 0].pack("C4") + canvas) + chunks +
               webp_chunk("EXIF", exif_prefix.b + tiff(orientation))
    end
    "RIFF".b + [chunks.bytesize + 4].pack("V") + "WEBP".b + chunks
  end

  def webp_chunk(name, data)
    name.b + [data.bytesize].pack("V") + data + ("\0".b * (data.bytesize % 2))
  end

  def vp8l(width, height)
    bits = +""
    put = ->(value, count) { count.times { |i| bits << value[i].to_s } }
    put.call(width - 1, 14)
    put.call(height - 1, 14)
    put.call(0, 7) # no alpha, version 0, no transform, colour cache or meta codes
    [160, 40, 40, 255, 0].each do |symbol| # green, red, blue, alpha, distance
      put.call(0b101, 3) # a simple code of one 8 bit symbol
      put.call(symbol, 8)
    end
    "\x2f".b + [bits].pack("b*")
  end

  # The TIFF part of EXIF, holding only the orientation tag.
  def tiff(orientation)
    "II*\0".b + [8, 1, 0x0112, 3, 1, orientation, 0].pack("VvvvVVV")
  end

  def app1(payload)
    "\xff\xe1".b + [payload.bytesize + 2].pack("n") + payload
  end

  def with_segments(jpeg, *segments)
    jpeg.byteslice(0, 2) + segments.join + jpeg.byteslice(2..)
  end

  def oriented_jpeg(jpeg, orientation)
    with_segments(jpeg, app1("Exif\0\0".b + tiff(orientation)))
  end

  # A baseline JPEG. Each 8x8 block has the colour the block given returns for its
  # column and row, plus `detail` seeded frequency terms so that it compresses
  # like a photograph rather than a flat fill. A progressive one holds only the
  # first scan, of the block colours.
  def jpeg(width, height, detail: 0, progressive: false)
    random = Random.new(1)
    # Code n of the AC table stands for "no zeros, then an n bit value"; 0 ends a block.
    tails = Array.new(64) do
      Array.new(detail) do
        value = [-1, 1].sample(random: random) * random.rand(1..15)
        format("%03b", value.abs.bit_length) + magnitude(value)
      end.join + "000"
    end
    bits = +""
    previous = [0, 0, 0]
    ((height + 7) / 8).times do |row|
      ((width + 7) / 8).times do |column|
        ycbcr(*yield(column, row)).each_with_index do |sample, component|
          dc = (sample - 128) * 8
          difference = dc - previous[component]
          previous[component] = dc
          bits << format("%04b", difference.abs.bit_length) << magnitude(difference)
          bits << (component.zero? ? tails[random.rand(64)] : "000") unless progressive
        end
      end
    end
    frame = progressive ? { frame: 0xc2, spectral_end: 0 } : {}
    jpeg_headers(width, height, **frame) + scan(bits)
  end

  # A one colour CMYK JPEG as Adobe writes it: inverted samples and an APP14 mark.
  def cmyk_jpeg(width, height, samples)
    bits = +""
    ((width + 7) / 8 * ((height + 7) / 8)).times do |block|
      samples.each do |sample|
        difference = block.zero? ? (sample - 128) * 8 : 0
        bits << format("%04b", difference.abs.bit_length) << magnitude(difference) << "000"
      end
    end
    adobe = "\xff\xee".b + [14].pack("n") + "Adobe".b + [100, 0, 0, 0].pack("nnnC")
    with_segments(jpeg_headers(width, height, components: samples.size) + scan(bits), adobe)
  end

  # The entropy coded data of a scan and the end of the image.
  def scan(bits)
    bits << ("1" * (-bits.size % 8))
    [bits].pack("B*").gsub("\xff".b, "\xff\x00".b) + "\xff\xd9".b
  end

  def magnitude(value)
    size = value.abs.bit_length
    return "" if size.zero?

    format("%0*b", size, value.positive? ? value : value + (1 << size) - 1)
  end

  def ycbcr(red, green, blue)
    [
      (0.299 * red) + (0.587 * green) + (0.114 * blue),
      128 - (0.168736 * red) - (0.331264 * green) + (0.5 * blue),
      128 + (0.5 * red) - (0.418688 * green) - (0.081312 * blue)
    ].map { |sample| sample.round.clamp(0, 255) }
  end

  # A flat JPEG with one scan for each colour plane instead of one for all.
  def planar_jpeg(width, height, samples)
    blocks = (width + 7) / 8 * ((height + 7) / 8)
    scans = samples.map.with_index(1) do |sample, id|
      bits = +""
      blocks.times do |block|
        difference = block.zero? ? (sample - 128) * 8 : 0
        bits << format("%04b", difference.abs.bit_length) << magnitude(difference) << "000"
      end
      scan_header([id]) + scan(bits).delete_suffix("\xff\xd9".b)
    end
    frame_headers(width, height, 3) + scans.join + "\xff\xd9".b
  end

  def jpeg_headers(width, height, components: 3, frame: 0xc0, spectral_end: 63)
    frame_headers(width, height, components, frame: frame) +
      scan_header((1..components).to_a, spectral_end: spectral_end)
  end

  def segment(marker, body)
    [0xff, marker, body.bytesize + 2].pack("CCn") + body
  end

  def scan_header(ids, spectral_end: 63)
    segment(0xda, [ids.size, *ids.flat_map { |id| [id, 0] }, 0, spectral_end, 0].pack("C*"))
  end

  def frame_headers(width, height, components, frame: 0xc0)
    ids = (1..components).to_a
    codes = ->(length, count) { Array.new(16) { |i| i + 1 == length ? count : 0 } }
    "\xff\xd8".b +
      segment(0xdb, [0, *Array.new(64, 1)].pack("C*")) +
      segment(frame, [8, height, width, components, *ids.flat_map { |id| [id, 0x11, 0] }].pack("CnnC*")) +
      segment(0xc4, [0x00, *codes.call(4, 12), *0..11].pack("C*")) +
      segment(0xc4, [0x10, *codes.call(3, 5), *0..4].pack("C*"))
  end

  # A textured picture of the size of a camera photograph or smaller.
  def photo(width, height)
    jpeg(width, height, detail: 8) { |column, row| [column % 256, row % 256, (column + row) % 256] }
  end
end

# REQ-RTUI-9: an image is made to fit a size and a byte limit the way Pi's
# image-resize-core.ts does it. max_bytes counts base64 bytes. formats lists the
# MIME types the caller can use.
RSpec.describe "Ratatui::ImageData.fit" do
  include ImageFixtures

  # Pi's limits.
  def fit(bytes, max_width: 2000, max_height: 2000, max_bytes: 4_718_592, **options)
    Ratatui::ImageData.fit(bytes, max_width: max_width, max_height: max_height, max_bytes: max_bytes, **options)
  end

  def base64_size(bytes)
    (bytes.bytesize + 2) / 3 * 4
  end

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  # Why a spec that reads peak memory is skipped, or false.
  def self.no_peaks
    !File.exist?("/proc/self/status") && "needs /proc to read peak memory"
  end

  # Fits `bytes` in a child process, after a small call so that one-time set-up is
  # not counted. Returns the size of the result or the error message, then how far
  # the call raised the child's peak memory in kB: VmHWM, the most it has used, and
  # VmPeak, the most it has asked for.
  def fit_in_child(bytes)
    script = <<~'RUBY'
      require "ratatui"
      def peaks = %w[VmHWM VmPeak].map { |name| File.read("/proc/self/status")[/#{name}:\s+(\d+)/, 1].to_i }
      def fit(path) = Ratatui::ImageData.fit(File.binread(path), max_width: 2000, max_height: 2000, max_bytes: 4_718_592)
      fit(ARGV[0])
      before = peaks
      begin
        result = fit(ARGV[1])
        puts "accepted #{result.width}x#{result.height}"
      rescue Ratatui::ImageData::Error => e
        puts e.message.lines.first
      end
      puts peaks.zip(before).map { |after, start| after - start }.join(" ")
    RUBY
    paths = [png(flat(8, 8)), bytes].map do |content|
      Tempfile.create("image").tap do |file|
        file.binmode.write(content)
        file.close
      end.path
    end
    begin
      lib = File.expand_path("../lib", __dir__)
      output = IO.popen([RbConfig.ruby, "-I", lib, "-e", script, *paths], err: %i[child out], &:read)
    ensure
      paths.each { |path| File.delete(path) }
    end
    raise "the child failed: #{output}" unless Process.last_status.success?

    message, growth = output.lines(chomp: true).last(2)
    [message, *growth.split.map { |kilobytes| Integer(kilobytes) }]
  end

  def sizes(result)
    [[result.original_width, result.original_height], [result.width, result.height]]
  end

  # The width and height written in the bytes of a PNG or a JPEG.
  def written_size(data)
    return data.unpack("@16NN") if data.start_with?("\x89PNG".b)

    offset = 2
    loop do
      marker, length = data.unpack("@#{offset + 1}Cn")
      return data.unpack("@#{offset + 5}nn").reverse if marker.between?(0xc0, 0xc2)

      offset += length + 2
    end
  end

  # A result that was encoded again: what it says matches what its bytes hold.
  def expect_encoded(result, width:, height:, mime_types: %w[image/png image/jpeg])
    expect(mime_types).to include(result.mime_type)
    expect(result.data.encoding).to eq(Encoding::BINARY)
    expect(result.data).to start_with(result.mime_type == "image/png" ? "\x89PNG".b : "\xff\xd8".b)
    expect([result.width, result.height, result.resized?]).to eq([width, height, true])
    expect(written_size(result.data)).to eq([width, height])
  end

  def expect_original(result, bytes, mime_type:, width:, height:)
    expect(result.data).to eq(bytes)
    expect([result.mime_type, result.resized?]).to eq([mime_type, false])
    expect(sizes(result)).to eq([[width, height], [width, height]])
  end

  # The RGBA rows of an 8 bit RGB or RGBA PNG that is not interlaced.
  def rgba_rows(png)
    width, height, depth, color = png.unpack("@16NNCC")
    expect(depth).to eq(8)
    channels = { 2 => 3, 6 => 4 }.fetch(color)
    stride = width * channels
    raw = Zlib::Inflate.inflate(png_data(png)).bytes
    previous = Array.new(stride, 0)
    Array.new(height) do |y|
      filter, *line = raw[y * (stride + 1), stride + 1]
      previous = unfilter(filter, line, previous, channels)
      previous.each_slice(channels).map { |pixel| pixel.size == 3 ? pixel + [255] : pixel }
    end
  end

  def png_data(png)
    data = "".b
    offset = 8
    while offset < png.bytesize
      length, type = png.unpack("@#{offset}Na4")
      data << png.byteslice(offset + 8, length) if type == "IDAT"
      offset += length + 12
    end
    data
  end

  def unfilter(filter, line, above, channels)
    line.each_index do |i|
      left = i < channels ? 0 : line[i - channels]
      corner = i < channels ? 0 : above[i - channels]
      predicted = [0, left, above[i], (left + above[i]) / 2, paeth(left, above[i], corner)].fetch(filter)
      line[i] = (line[i] + predicted) & 255
    end
  end

  def paeth(left, above, corner)
    estimate = left + above - corner
    [left, above, corner].min_by { |value| (estimate - value).abs }
  end

  describe "input classes" do
    it "returns the original bytes of a PNG within 2000x2000" do
      bytes = png(flat(2000, 2000)).freeze
      expect_original(fit(bytes), bytes, mime_type: "image/png", width: 2000, height: 2000)
      expect_encoded(fit(png(flat(2001, 10))), width: 2000, height: 10)
    end

    it "shrinks a 4000x1000 JPEG to 2000x500" do
      bytes = jpeg(4000, 1000) { [40, 90, 200] }
      result = fit(bytes)
      expect_encoded(result, width: 2000, height: 500)
      expect([result.original_width, result.original_height]).to eq([4000, 1000])
      expect(base64_size(result.data)).to be < 4_718_592
    end

    it "keeps a 1x1 image" do
      bytes = png(flat(1, 1))
      expect_original(fit(bytes), bytes, mime_type: "image/png", width: 1, height: 1)
    end

    it "keeps the transparency of a PNG it shrinks" do
      row = ([0, 0, 0, 0] * 32 + [220, 30, 30, 255] * 32).pack("C*")
      bytes = png([row] * 64, alpha: true)
      expect_original(fit(bytes), bytes, mime_type: "image/png", width: 64, height: 64)

      result = fit(bytes, max_width: 32)
      expect_encoded(result, width: 32, height: 32, mime_types: ["image/png"])
      pixels = rgba_rows(result.data)
      expect(pixels[16][4].last).to eq(0)
      expect(pixels[16][27]).to eq([220, 30, 30, 255])
    end

    it "keeps a BMP within the limits and converts one it has to shrink" do
      bytes = bmp(flat(40, 20))
      expect_original(fit(bytes), bytes, mime_type: "image/bmp", width: 40, height: 20)
      expect_encoded(fit(bytes, max_width: 10), width: 10, height: 5, mime_types: ["image/png"])
    end

    %w[gif webp].each do |format|
      it "keeps a #{format.upcase} within the limits and converts one it has to shrink" do
        bytes = send(format, 40, 20)
        expect_original(fit(bytes), bytes, mime_type: "image/#{format}", width: 40, height: 20)
        expect_encoded(fit(bytes, max_width: 10), width: 10, height: 5, mime_types: ["image/png"])
      end
    end

    # Quadrants of the picture as stored: red, green on top, blue, white below.
    # The expected values are where EXIF says each of them is shown.
    it "turns a JPEG the way its EXIF orientation says" do
      colors = { red: [220, 30, 30], green: [30, 200, 30], blue: [30, 30, 220], white: [240, 240, 240] }
      stored = jpeg(64, 32) { |column, row| colors.values[(row < 2 ? 0 : 2) + (column < 4 ? 0 : 1)] }
      shown = {
        1 => %i[red green blue white], 2 => %i[green red white blue],
        3 => %i[white blue green red], 4 => %i[blue white red green],
        5 => %i[red blue green white], 6 => %i[blue red white green],
        7 => %i[white green blue red], 8 => %i[green white red blue]
      }
      shown.each do |orientation, quadrants|
        width, height = orientation <= 4 ? [32, 16] : [16, 32]
        result = fit(oriented_jpeg(stored, orientation), max_width: 32, max_height: 32)
        expect_encoded(result, width: width, height: height, mime_types: ["image/png"])
        expect([result.original_width, result.original_height])
          .to eq(orientation <= 4 ? [64, 32] : [32, 64])
        pixels = rgba_rows(result.data)
        found = [[1, 1], [3, 1], [1, 3], [3, 3]].map do |x, y|
          pixel = pixels[height * y / 4][width * x / 4]
          colors.min_by { |_, color| color.zip(pixel).sum { |a, b| (a - b).abs } }.first
        end
        expect(found).to eq(quadrants), "orientation #{orientation}: #{found}"
      end
    end

    it "reports the turned size of a rotated JPEG that it does not encode again" do
      bytes = oriented_jpeg(jpeg(64, 32) { [40, 90, 200] }, 6)
      expect_original(fit(bytes), bytes, mime_type: "image/jpeg", width: 32, height: 64)
    end

    it "finds the orientation behind an XMP segment" do
      xmp = app1("http://ns.adobe.com/xap/1.0/\0<x:xmpmeta/>".b)
      exif = app1("Exif\0\0".b + tiff(6))
      bytes = with_segments(jpeg(64, 32) { [40, 90, 200] }, xmp, exif)
      expect(sizes(fit(bytes))).to eq([[32, 64], [32, 64]])
    end

    it "reads the EXIF orientation of a WebP" do
      expect(sizes(fit(webp(40, 20, orientation: 6)))).to eq([[20, 40], [20, 40]])
      prefixed = webp(40, 20, orientation: 6, exif_prefix: "Exif\0\0")
      expect(sizes(fit(prefixed))).to eq([[20, 40], [20, 40]])
    end
  end

  describe "Pi's sizing and encoding" do
    it "limits the width and then the height, rounding to the nearest pixel" do
      expect_encoded(fit(png(flat(400, 300)), max_width: 100, max_height: 50), width: 67, height: 50)
      expect_encoded(fit(png(flat(1000, 3000))), width: 667, height: 2000)
    end

    # Pi rounds the height to 0 here and fails.
    it "keeps at least one pixel of a very thin image" do
      expect_encoded(fit(png(flat(4000, 1)), max_width: 100), width: 100, height: 1)
    end

    it "encodes again an image whose base64 size is not below max_bytes" do
      bytes = png(flat(64, 64), compression: Zlib::NO_COMPRESSION).freeze
      expect_original(fit(bytes, max_bytes: base64_size(bytes) + 1), bytes,
                      mime_type: "image/png", width: 64, height: 64)
      result = fit(bytes, max_bytes: base64_size(bytes))
      expect_encoded(result, width: 64, height: 64)
      expect(base64_size(result.data)).to be < base64_size(bytes)
    end

    it "takes the smaller of PNG and JPEG" do
      # Small enough that a flat PNG is far below the fixed tables of a JPEG.
      expect_encoded(fit(png(flat(600, 600)), max_width: 64), width: 64, height: 64,
                                                              mime_types: ["image/png"])
      expect_encoded(fit(png(noise(600, 600)), max_width: 400), width: 400, height: 400,
                                                                mime_types: ["image/jpeg"])
    end

    it "lowers the JPEG quality before it makes the image smaller" do
      bytes = bmp(noise(256, 256))
      first = fit(bytes, max_bytes: base64_size(bytes))
      expect_encoded(first, width: 256, height: 256, mime_types: ["image/jpeg"])
      lower = fit(bytes, max_bytes: base64_size(first.data))
      expect_encoded(lower, width: 256, height: 256, mime_types: ["image/jpeg"])
      expect(base64_size(lower.data)).to be < base64_size(first.data)
    end

    it "shrinks to three quarters at a time when quality is not enough" do
      result = fit(bmp(noise(256, 256)), max_bytes: 4000)
      expect([192, 144, 108, 81, 60, 45]).to include(result.width)
      expect_encoded(result, width: result.width, height: result.width, mime_types: ["image/jpeg"])
      expect(base64_size(result.data)).to be < 4000
    end
  end

  describe "colour" do
    # Pi resizes with Photon, on 8 bit pixels, and writes no colour profile.
    it "writes 8 bit RGB for 16 bit, grey and CMYK input" do
      {
        [220, 30, 30] => raw_png(40, 20, depth: 16, color: 2, pixel: [0xdc00, 0x1e00, 0x1e00].pack("n3")),
        [90, 90, 90] => raw_png(40, 20, depth: 8, color: 0, pixel: [90].pack("C")),
        [255, 0, 0] => cmyk_jpeg(40, 20, [255, 0, 0, 255])
      }.each do |colour, bytes|
        result = fit(bytes, max_width: 10)
        expect_encoded(result, width: 10, height: 5, mime_types: ["image/png"])
        pixel = rgba_rows(result.data)[2][5]
        expect(pixel.first(3).zip(colour).map { |a, b| (a - b).abs }.max).to be <= 3, "#{pixel} for #{colour}"
      end
    end

    it "reads a JPEG with a scan for each colour plane" do
      result = fit(planar_jpeg(40, 24, [90, 128, 128]), max_width: 10)
      expect_encoded(result, width: 10, height: 6, mime_types: ["image/png"])
      expect(rgba_rows(result.data)[3][5]).to eq([90, 90, 90, 255])
    end

    it "drops an embedded colour profile when it encodes again" do
      plain = png(flat(40, 20))
      profile = png_chunk("iCCP", "profile\0\0".b + Zlib::Deflate.deflate("not applied"))
      bytes = plain.byteslice(0, 33) + profile + plain.byteslice(33..)
      expect_original(fit(bytes), bytes, mime_type: "image/png", width: 40, height: 20)
      expect(fit(bytes, max_width: 10).data).not_to include("iCCP")
    end
  end

  describe "threads" do
    it "gives two calls running at once their own results" do
      pictures = [photo(2400, 1600), png(flat(3000, 1000))]
      alone = pictures.map { |bytes| fit(bytes) }
      together = pictures.map { |bytes| Thread.new { fit(bytes) } }.map(&:value)
      expect(together).to eq(alone)
    end

    it "works on a copy, so the string may change during and after the call" do
      bytes = photo(4000, 3000)
      worker = Thread.new { fit(bytes) }
      sleep 0.05
      bytes.replace("gone".b)
      expect(sizes(worker.value)).to eq([[4000, 3000], [2000, 1500]])

      small = png(flat(4, 4))
      kept = fit(small)
      small << "changed".b
      expect(kept.data).to eq(png(flat(4, 4)))
    end
  end

  describe "formats the caller can use" do
    # What a model API accepts.
    let(:accepted) { %w[image/png image/jpeg image/gif image/webp] }

    # Encoded again at its own size: the pixels were not resized.
    def expect_converted(result, mime_type:, width:, height:)
      expect([result.mime_type, result.resized?]).to eq([mime_type, false])
      expect(result.data).to start_with(mime_type == "image/png" ? "\x89PNG".b : "\xff\xd8".b)
      expect(sizes(result)).to eq([[width, height], [width, height]])
      expect(written_size(result.data)).to eq([width, height])
    end

    it "encodes a BMP the caller cannot use as a PNG of the same size" do
      result = fit(bmp(flat(40, 20)), formats: accepted)
      expect_converted(result, mime_type: "image/png", width: 40, height: 20)
      expect(rgba_rows(result.data)[10][20]).to eq([220, 30, 30, 255])
    end

    it "keeps an original whose format is listed" do
      {
        "image/png" => png(flat(40, 20)), "image/jpeg" => jpeg(40, 20) { [40, 90, 200] },
        "image/gif" => gif(40, 20), "image/webp" => webp(40, 20)
      }.each do |mime_type, bytes|
        expect_original(fit(bytes, formats: accepted), bytes, mime_type: mime_type, width: 40, height: 20)
      end
    end

    it "encodes any original that is not listed, turned as its EXIF says" do
      [gif(40, 20), webp(40, 20)].each do |bytes|
        expect_converted(fit(bytes, formats: ["image/png"]), mime_type: "image/png", width: 40, height: 20)
      end
      turned = oriented_jpeg(jpeg(64, 32) { [40, 90, 200] }, 6)
      expect_converted(fit(turned, formats: ["image/png"]), mime_type: "image/png", width: 32, height: 64)
    end

    it "writes a listed format even when the other one is smaller" do
      expect_encoded(fit(png(noise(600, 600)), max_width: 400, formats: ["image/png"]),
                     width: 400, height: 400, mime_types: ["image/png"])
      expect_encoded(fit(png(flat(600, 600)), max_width: 64, formats: ["image/jpeg"]),
                     width: 64, height: 64, mime_types: ["image/jpeg"])
      expect_converted(fit(png(flat(40, 20)), formats: ["image/jpeg"]),
                       mime_type: "image/jpeg", width: 40, height: 20)
    end

    it "searches as usual when the converted image is over max_bytes" do
      result = fit(bmp(noise(64, 64)), max_bytes: 8000, formats: accepted)
      expect_encoded(result, width: 64, height: 64, mime_types: ["image/jpeg"])
      expect(base64_size(result.data)).to be < 8000
    end

    it "raises when no listed format can be written" do
      [["image/webp"], []].each do |formats|
        expect { fit(bmp(flat(40, 20)), formats: formats) }
          .to raise_error(Ratatui::ImageData::Error, /formats/)
      end
    end
  end

  describe "untrusted bytes" do
    def expect_refused(bytes, reason)
      expect { fit(bytes) }.to raise_error(Ratatui::ImageData::Error, reason)
    end

    it "rejects bytes that are not an image" do
      ["", "hello world\n", "\x89PNG\r\n\x1a\n".b + "not a chunk"].each do |bytes|
        expect_refused(bytes, /format|decode/i)
      end
    end

    # Within every limit, so only decoding it can tell that pixels are missing.
    it "rejects a PNG cut off in the middle" do
      whole = png(noise(64, 64))
      expect_refused(whole.byteslice(0, whole.bytesize / 2), /decode/i)
    end

    # What follows the end of image mark, as in a motion photo, is not looked at.
    it "rejects a JPEG cut off in the middle" do
      whole = photo(64, 64)
      [whole.bytesize / 2, whole.bytesize - 2].each do |length|
        expect_refused(whole.byteslice(0, length), /truncated/)
      end
      followed = whole + "video".b
      expect_original(fit(followed), followed, mime_type: "image/jpeg", width: 64, height: 64)
    end

    # A cut, or a few flipped bytes anywhere or in the headers.
    def damage(bytes, random, kind)
      copy = bytes.dup
      return copy.byteslice(0, random.rand(copy.bytesize)) if kind.zero?

      reach = kind == 1 ? copy.bytesize : [copy.bytesize, 64].min
      random.rand(1..8).times do
        at = random.rand(reach)
        copy.setbyte(at, copy.getbyte(at) ^ random.rand(1..255))
      end
      copy
    end

    # Seeded damage, run in a child so that an abort or a runaway allocation shows
    # as what it is rather than ending these specs.
    it "raises nothing but ImageData::Error for damaged images", skip: no_peaks do
      alpha = png([([0, 0, 0, 0] * 24 + [220, 30, 30, 255] * 24).pack("C*")] * 32, alpha: true)
      plain = jpeg(48, 32, detail: 4) { [40, 90, 200] }
      fixtures = [
        png(noise(48, 32)), alpha, plain, jpeg(48, 32, progressive: true) { [40, 90, 200] },
        cmyk_jpeg(48, 32, [255, 0, 0, 255]), oriented_jpeg(plain, 6), gif(48, 32),
        webp(48, 32, orientation: 6), bmp(noise(48, 32))
      ]
      random = Random.new(1)
      damaged = fixtures.flat_map { |bytes| Array.new(150) { |i| damage(bytes, random, i % 3) } }
      script = <<~'RUBY'
        require "ratatui"
        def peak = File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i
        cases = Marshal.load(File.binread(ARGV[0]))
        before = peak
        outcomes = cases.map do |bytes|
          Ratatui::ImageData.fit(bytes, max_width: 16, max_height: 16, max_bytes: 100_000)
          :fitted
        rescue Ratatui::ImageData::Error
          :refused
        end
        puts "#{outcomes.size} #{outcomes.uniq.sort.join(",")} #{peak - before}"
      RUBY
      output = Tempfile.create("damaged") do |file|
        file.binmode.write(Marshal.dump(damaged))
        file.close
        lib = File.expand_path("../lib", __dir__)
        IO.popen([RbConfig.ruby, "-I", lib, "-e", script, file.path], err: %i[child out], &:read)
      end
      expect(Process.last_status).to be_success, output
      count, outcomes, growth = output.lines.last.split
      expect([count, outcomes]).to eq([damaged.size.to_s, "fitted,refused"])
      # Flipped sizes may claim a large picture, but never past the limits.
      expect(Integer(growth)).to be < 1024 * 1024
    end

    # Examples tagged native_memory assert peak memory, which an emulated CI job
    # does not read as a machine does; those tagged native_speed assert time,
    # which no shared runner does.
    def expect_refused_unread(bytes, reason)
      message, used, reserved = fit_in_child(bytes)
      expect(message).to match(reason)
      expect(used).to be < 32 * 1024
      expect(reserved).to be < 256 * 1024
    end

    it "refuses a PNG claiming 100000x100000 before using the memory", :native_memory, skip: no_peaks do
      expect_refused_unread(claimed_png(100_000, 100_000), /100000x100000/)
    end

    it "refuses a picture beyond 150 megapixels from its header", :native_memory, skip: no_peaks do
      expect_refused_unread(claimed_png(13_000, 12_000), /13000x12000/)
      expect_refused_unread(claimed_png(16_320, 12_240), /16320x12240/)
    end

    # 137 megapixels in three full colour planes: the decoder would hold 1.2 GB.
    it "refuses a progressive JPEG whose decoding is estimated above 1 GB", :native_memory, skip: no_peaks do
      header = jpeg_headers(12_500, 11_000, frame: 0xc2, spectral_end: 0) + "\xff\xd9".b
      expect_refused_unread(header, /12500x11000.*1 GB/)
    end

    # The decoder holds four bytes for each sample of such a picture: 1.3 GB.
    it "refuses a JPEG of separate scans whose decoding is estimated above 1 GB", :native_memory, skip: no_peaks do
      header = frame_headers(12_000, 9000, 3) + scan_header([1]) + "\xff\xd9".b
      expect_refused_unread(header, /12000x9000.*1 GB/)
    end

    # The canvas is within every limit, but the frame alone would be 1.6 GB.
    it "refuses a GIF frame that needs more than the decoder may allocate", :native_memory, skip: no_peaks do
      expect_refused_unread(gif(4, 4, frame: [20_000, 20_000]), /decode/i)
    end

    # 144 megapixels of 16 bit RGBA are 1.1 GB once decoded.
    it "refuses pixels that need more than the decoder may allocate", :native_memory, skip: no_peaks do
      expect_refused_unread(claimed_png(12_000, 12_000, depth: 16, color: 6), /\A(?!accepted)/)
    end
  end

  describe "cost", :native_speed do
    it "shrinks a 4000x3000 photo within 3 seconds" do
      bytes = photo(4000, 3000)
      started = now
      result = fit(bytes)
      expect(now - started).to be < 3
      expect_encoded(result, width: 2000, height: 1500)
      expect(base64_size(result.data)).to be < 4_718_592
    end

    it "lets other threads run while it shrinks" do
      bytes = photo(4000, 3000)
      ticks = []
      running = true
      ticker = Thread.new do
        while running
          ticks << now
          sleep 0.01
        end
      end
      sleep 0.05
      started = now
      fit(bytes)
      finished = now
      running = false
      ticker.join
      during = ticks.count { |tick| tick > started && tick < finished }
      expect(during).to be >= [((finished - started) / 0.05).floor, 3].max
    end
  end

  describe "cost of large and long work" do
    it "reads a 108 megapixel phone photo in less than 1 GB", :native_memory, skip: no_peaks do
      message, used, = fit_in_child(jpeg(12_000, 9000) { |column, row| [column % 256, row % 256, 128] })
      expect(message).to eq("accepted 2000x1500")
      expect(used).to be < 1024 * 1024
    end

    it "reads a 108 megapixel progressive photo of full colour planes within 1 GB", :native_memory, skip: no_peaks do
      bytes = jpeg(12_000, 9000, progressive: true) { |column, row| [column % 256, row % 256, 128] }
      message, used, = fit_in_child(bytes)
      expect(message).to eq("accepted 2000x1500")
      expect(used).to be < 1024 * 1024
    end

    # Nothing meets a max_bytes of 1, so every size and quality step is tried. An
    # interrupt is seen long before the end only if the search looks between them.
    # The seconds a search through every size and quality takes, and those from
    # an interrupt of it to its end.
    def interrupted_search
      stop = Class.new(StandardError)
      bytes = photo(4000, 3000)
      started = now
      expect { fit(bytes, max_bytes: 1) }.to raise_error(Ratatui::ImageData::Error)
      whole = now - started
      worker = Thread.new do
        Thread.current.report_on_exception = false
        fit(bytes, max_bytes: 1)
      end
      sleep whole / 10
      asked = now
      worker.raise(stop)
      expect { worker.value }.to raise_error(stop)
      [whole, now - asked]
    end

    it "raises the interrupt of a thread that is searching for a size" do
      interrupted_search
    end

    it "stops between attempts when the thread is interrupted", :native_speed do
      whole, left = interrupted_search
      expect(left).to be < whole / 3
    end
  end

  describe "the result" do
    it "cannot be changed" do
      result = fit(png(flat(4, 4)))
      expect { result.width = 1 }.to raise_error(NoMethodError)
      expect { result[:width] = 1 }.to raise_error(NoMethodError)
    end

    # Data came with Ruby 3.2, and the gem supports 3.1.
    it "loads and fits where Ruby has no Data class" do
      script = <<~'RUBY'
        Object.send(:remove_const, :Data) if Object.const_defined?(:Data)
        require "ratatui"
        result = Ratatui::ImageData.fit(File.binread(ARGV[0]), max_width: 4, max_height: 4, max_bytes: 1000)
        print result.width, "x", result.height, " ", result.resized?
      RUBY
      output = Tempfile.create("image") do |file|
        file.binmode.write(png(flat(8, 8)))
        file.close
        lib = File.expand_path("../lib", __dir__)
        IO.popen([RbConfig.ruby, "-I", lib, "-e", script, file.path], err: %i[child out], &:read)
      end
      expect(output).to eq("4x4 true")
    end
  end

  describe "failures" do
    it "raises an error with the reason when the image cannot be made small enough" do
      [png(flat(1, 1)), png(noise(64, 64))].each do |bytes|
        expect { fit(bytes, max_bytes: 1) }.to raise_error(Ratatui::ImageData::Error, /max_bytes/)
      end
    end

    it "rejects limits that are missing or below 1" do
      bytes = png(flat(4, 4))
      expect { Ratatui::ImageData.fit(bytes, max_width: 4, max_height: 4) }
        .to raise_error(ArgumentError, "missing keyword: :max_bytes")
      [{ max_width: 0 }, { max_height: 0 }, { max_bytes: 0 }].each do |limit|
        expect { fit(bytes, **limit) }.to raise_error(ArgumentError)
      end
    end
  end
end
