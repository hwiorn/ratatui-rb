use std::{collections::vec_deque::VecDeque, io, time::Duration};

#[cfg(unix)]
use crate::event::source::unix::UnixInternalEventSource;
#[cfg(windows)]
use crate::event::source::windows::WindowsEventSource;
#[cfg(feature = "event-stream")]
use crate::event::sys::Waker;
use crate::event::{filter::Filter, source::EventSource, timeout::PollTimeout, InternalEvent};

/// Can be used to read `InternalEvent`s.
pub(crate) struct InternalEventReader {
    events: VecDeque<InternalEvent>,
    source: Option<Box<dyn EventSource>>,
}

impl Default for InternalEventReader {
    fn default() -> Self {
        #[cfg(windows)]
        let source = WindowsEventSource::new();
        #[cfg(unix)]
        let source = UnixInternalEventSource::new();

        let source = source.ok().map(|x| Box::new(x) as Box<dyn EventSource>);

        InternalEventReader {
            source,
            events: VecDeque::with_capacity(32),
        }
    }
}

// A query may need to pass user input to reach its reply. Stop looking
// ahead instead of buffering arbitrarily many keys or multi-megabyte pastes.
// Never truncate a public event: a single paste can exceed this budget.
fn check_read_ahead(count: usize, bytes: usize) -> io::Result<()> {
    if count >= 4096 || bytes >= 1024 * 1024 {
        Err(io::Error::new(io::ErrorKind::WouldBlock, "pending input takes priority"))
    } else {
        Ok(())
    }
}

fn paste_bytes(event: &InternalEvent) -> usize {
    match event {
        #[cfg(feature = "bracketed-paste")]
        InternalEvent::Event(crate::event::Event::Paste(text)) => text.capacity(),
        _ => 0,
    }
}

impl InternalEventReader {
    /// Clear stale replies, including those behind ordinary queued events.
    #[cfg(unix)]
    pub(crate) fn discard_pending(&mut self, deadline: std::time::Instant) -> io::Result<()> {
        self.events.retain(|event| matches!(event, InternalEvent::Event(_)));
        let mut bytes = self.events.iter().map(paste_bytes).sum();
        let source = self.source.as_mut().ok_or_else(|| {
            io::Error::new(io::ErrorKind::Other, "Failed to initialize input reader")
        })?;
        let mut wait = Duration::ZERO;
        while std::time::Instant::now() < deadline {
            check_read_ahead(self.events.len(), bytes)?;
            match source.try_read(Some(std::mem::take(&mut wait)))? {
                Some(event @ InternalEvent::Event(_)) => {
                    bytes += paste_bytes(&event);
                    self.events.push_back(event);
                }
                Some(_) => {}
                None if source.ready_for_query()? => return Ok(()),
                // A split character, escape or paste precedes the query. Wait
                // for its continuation, not a busy loop or a reply inside it.
                None => wait = deadline.saturating_duration_since(std::time::Instant::now()),
            }
        }
        Err(io::Error::new(io::ErrorKind::TimedOut, "input queue did not settle"))
    }

    /// Returns a `Waker` allowing to wake/force the `poll` method to return `Ok(false)`.
    #[cfg(feature = "event-stream")]
    pub(crate) fn waker(&self) -> Waker {
        self.source.as_ref().expect("reader source not set").waker()
    }

    pub(crate) fn poll<F>(&mut self, timeout: Option<Duration>, filter: &F) -> io::Result<bool>
    where
        F: Filter,
    {
        let mut bytes = 0;
        for event in &self.events {
            if filter.eval(event) {
                return Ok(true);
            }
            bytes += paste_bytes(event);
        }

        let event_source = self.source.as_mut().ok_or_else(|| {
            io::Error::new(io::ErrorKind::Other, "Failed to initialize input reader")
        })?;
        let timeout = PollTimeout::new(timeout);
        loop {
            check_read_ahead(self.events.len(), bytes)?;
            match event_source.try_read(timeout.leftover()) {
                Ok(None) => return Ok(false),
                Ok(Some(event)) => {
                    let matched = filter.eval(&event);
                    // No other query owns the reader. An unmatched internal
                    // reply is unsolicited and must not answer a future query.
                    if matched || matches!(event, InternalEvent::Event(_)) {
                        bytes += paste_bytes(&event);
                        self.events.push_back(event);
                    }
                    if matched {
                        return Ok(true);
                    }
                }
                Err(e) if e.kind() == io::ErrorKind::Interrupted => return Ok(false),
                Err(e) => return Err(e),
            }

            if timeout.elapsed() {
                return Ok(false);
            }
        }
    }

    pub(crate) fn read<F>(&mut self, filter: &F) -> io::Result<InternalEvent>
    where
        F: Filter,
    {
        loop {
            // Takes the first match and leaves every other event where it is.
            let matched = self.events.iter().position(|event| filter.eval(event));
            if let Some(event) = matched.and_then(|index| self.events.remove(index)) {
                return Ok(event);
            }

            let _ = self.poll(None, filter)?;
        }
    }
}

#[cfg(test)]
mod tests {
    use std::io;
    use std::{collections::VecDeque, time::Duration};

    #[cfg(unix)]
    use super::super::filter::CursorPositionFilter;
    use super::{super::Event, EventSource, Filter, InternalEvent, InternalEventReader};

    #[derive(Debug, Clone)]
    pub(crate) struct InternalEventFilter;

    impl Filter for InternalEventFilter {
        fn eval(&self, _: &InternalEvent) -> bool {
            true
        }
    }

    #[test]
    fn test_poll_fails_without_event_source() {
        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: None,
        };

        assert!(reader.poll(None, &InternalEventFilter).is_err());
        assert!(reader
            .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
            .is_err());
        assert!(reader
            .poll(Some(Duration::from_secs(10)), &InternalEventFilter)
            .is_err());
    }

    #[test]
    fn test_poll_returns_true_for_matching_event_in_queue_at_front() {
        let mut reader = InternalEventReader {
            events: vec![InternalEvent::Event(Event::Resize(10, 10))].into(),
            source: None,
        };

        assert!(reader.poll(None, &InternalEventFilter).unwrap());
    }

    #[test]
    #[cfg(unix)]
    fn test_poll_returns_true_for_matching_event_in_queue_at_back() {
        let mut reader = InternalEventReader {
            events: vec![
                InternalEvent::Event(Event::Resize(10, 10)),
                InternalEvent::CursorPosition(10, 20),
            ]
            .into(),
            source: None,
        };

        assert!(reader.poll(None, &CursorPositionFilter).unwrap());
    }

    #[test]
    fn test_read_returns_matching_event_in_queue_at_front() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let mut reader = InternalEventReader {
            events: vec![EVENT].into(),
            source: None,
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
    }

    #[test]
    #[cfg(unix)]
    fn test_read_returns_matching_event_in_queue_at_back() {
        const CURSOR_EVENT: InternalEvent = InternalEvent::CursorPosition(10, 20);

        let mut reader = InternalEventReader {
            events: vec![InternalEvent::Event(Event::Resize(10, 10)), CURSOR_EVENT].into(),
            source: None,
        };

        assert_eq!(reader.read(&CursorPositionFilter).unwrap(), CURSOR_EVENT);
    }

    #[test]
    #[cfg(unix)]
    fn test_read_does_not_consume_skipped_event() {
        const SKIPPED_EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));
        const CURSOR_EVENT: InternalEvent = InternalEvent::CursorPosition(10, 20);

        let mut reader = InternalEventReader {
            events: vec![SKIPPED_EVENT, CURSOR_EVENT].into(),
            source: None,
        };

        assert_eq!(reader.read(&CursorPositionFilter).unwrap(), CURSOR_EVENT);
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), SKIPPED_EVENT);
    }

    #[test]
    fn test_poll_timeouts_if_source_has_no_events() {
        let source = FakeSource::default();

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert!(!reader
            .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
            .unwrap());
    }

    #[test]
    fn test_poll_returns_true_if_source_has_at_least_one_event() {
        let source = FakeSource::with_events(&[InternalEvent::Event(Event::Resize(10, 10))]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert!(reader.poll(None, &InternalEventFilter).unwrap());
        assert!(reader
            .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
            .unwrap());
    }

    #[test]
    fn test_reads_returns_event_if_source_has_at_least_one_event() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let source = FakeSource::with_events(&[EVENT]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
    }

    #[test]
    fn test_read_returns_events_if_source_has_events() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let source = FakeSource::with_events(&[EVENT, EVENT, EVENT]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
    }

    #[test]
    fn test_poll_returns_false_after_all_source_events_are_consumed() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let source = FakeSource::with_events(&[EVENT, EVENT, EVENT]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert!(!reader
            .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
            .unwrap());
    }

    #[test]
    fn test_poll_propagates_error() {
        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(FakeSource::new(&[]))),
        };

        assert_eq!(
            reader
                .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
                .err()
                .map(|e| format!("{:?}", &e.kind())),
            Some(format!("{:?}", io::ErrorKind::Other))
        );
    }

    #[test]
    fn test_read_propagates_error() {
        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(FakeSource::new(&[]))),
        };

        assert_eq!(
            reader
                .read(&InternalEventFilter)
                .err()
                .map(|e| format!("{:?}", &e.kind())),
            Some(format!("{:?}", io::ErrorKind::Other))
        );
    }

    #[test]
    fn test_poll_continues_after_error() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let source = FakeSource::new(&[EVENT, EVENT]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert!(reader.read(&InternalEventFilter).is_err());
        assert!(reader
            .poll(Some(Duration::from_secs(0)), &InternalEventFilter)
            .unwrap());
    }

    #[test]
    fn test_read_continues_after_error() {
        const EVENT: InternalEvent = InternalEvent::Event(Event::Resize(10, 10));

        let source = FakeSource::new(&[EVENT, EVENT]);

        let mut reader = InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(source)),
        };

        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
        assert!(reader.read(&InternalEventFilter).is_err());
        assert_eq!(reader.read(&InternalEventFilter).unwrap(), EVENT);
    }

    #[cfg(unix)]
    fn reader_with(input: &[InternalEvent]) -> InternalEventReader {
        InternalEventReader {
            events: VecDeque::new(),
            source: Some(Box::new(FakeSource::with_events(input))),
        }
    }

    #[cfg(unix)]
    #[test]
    fn unsolicited_replies_do_not_accumulate() {
        use super::super::filter::EventFilter;
        let mut input = vec![InternalEvent::CursorPosition(1, 2); 4096];
        input.push(InternalEvent::PrimaryDeviceAttributes);
        let key = InternalEvent::Event(Event::Resize(3, 4));
        input.push(key.clone());
        let mut reader = reader_with(&input);
        assert_eq!(reader.read(&EventFilter).unwrap(), key);
        assert!(reader.events.is_empty());
    }

    #[cfg(unix)]
    #[test]
    fn probe_stops_reading_ahead_but_preserves_input() {
        use super::super::filter::{EventFilter, KeyboardEnhancementFlagsFilter};
        let mut input: Vec<_> = (0..8192).map(|i| InternalEvent::Event(Event::Resize(i, 1))).collect();
        input.push(InternalEvent::PrimaryDeviceAttributes);
        for preflight in [true, false] {
            let mut reader = reader_with(&input);
            let filter = KeyboardEnhancementFlagsFilter;
            let result = if preflight {
                reader.discard_pending(std::time::Instant::now() + Duration::from_secs(2))
            } else {
                reader.poll(Some(Duration::from_secs(2)), &filter).map(|_| ())
            };
            assert!(result.is_err());
            assert!(reader.events.len() <= 4096);
            for event in &input[..8192] {
                assert_eq!(&reader.read(&EventFilter).unwrap(), event);
            }
        }
    }

    #[cfg(all(unix, feature = "bracketed-paste"))]
    #[test]
    fn probe_never_queues_many_large_pastes() {
        use super::super::filter::{EventFilter, KeyboardEnhancementFlagsFilter};
        let paste = InternalEvent::Event(Event::Paste("x".repeat(1024 * 1024)));
        let input = [paste.clone(), paste.clone(), InternalEvent::PrimaryDeviceAttributes];
        let mut reader = reader_with(&input);
        assert!(reader.poll(Some(Duration::from_secs(2)), &KeyboardEnhancementFlagsFilter).is_err());
        assert_eq!(reader.events.len(), 1);
        assert_eq!(reader.read(&EventFilter).unwrap(), paste);
        assert_eq!(reader.read(&EventFilter).unwrap(), paste);
    }

    #[derive(Default)]
    struct FakeSource {
        events: VecDeque<InternalEvent>,
        error: Option<io::Error>,
    }

    impl FakeSource {
        fn new(events: &[InternalEvent]) -> FakeSource {
            FakeSource {
                events: events.to_vec().into(),
                error: Some(io::Error::new(io::ErrorKind::Other, "")),
            }
        }

        fn with_events(events: &[InternalEvent]) -> FakeSource {
            FakeSource {
                events: events.to_vec().into(),
                error: None,
            }
        }
    }

    impl EventSource for FakeSource {
        fn try_read(&mut self, _timeout: Option<Duration>) -> io::Result<Option<InternalEvent>> {
            // Return error if set in case there's just one remaining event
            if self.events.len() == 1 {
                if let Some(error) = self.error.take() {
                    return Err(error);
                }
            }

            // Return all events from the queue
            if let Some(event) = self.events.pop_front() {
                return Ok(Some(event));
            }

            // Return error if there're no more events
            if let Some(error) = self.error.take() {
                return Err(error);
            }

            // Timeout
            Ok(None)
        }

        #[cfg(feature = "event-stream")]
        fn waker(&self) -> super::super::sys::Waker {
            unimplemented!();
        }
    }
}
