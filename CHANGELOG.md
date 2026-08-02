# Changelog

- Add ClipDrop scaffold: README, task journal, iOS App Clip send-flow spike, make-or-break spec, AASA template, and deferred Android receiver notes

- Add docs/IOS_IMPL_PLAN.md with per-item implementation plans for all 21 iOS checklist items and update the journal's next-step tracks.

- Update JOURNAL.md NEXT STEP to reference the ordered EXECUTION_PLAN A0–A6 on-box steps

- Add ClipDrop iOS checklist, implementation plan, research findings, PROTOCOL.md v0, and Python protocol tools (reference receiver, mimic sender, tests)

- Harden protocol receiver with frame/size limits, read timeout, streamed-to-disk writes, and 0-file support; document the limits as normative

- Harden the reference receiver and mimic sender (atomic .part rename, name sanitization, MAX_FILES/bool-size rejection, constant-time code check) and document the v0 limits in PROTOCOL.md

- Reference receiver enforces required META index/count, byte-safe 255-byte name/dedupe caps, mime validation, and unique mkstemp temp files, with PROTOCOL.md and tests updated to match.

- Terminate the receiver subprocess when it fails to come up and drain its stderr in the protocol test; note per-file (non-transactional) atomicity in PROTOCOL.md.

- Document NFC-tag App Clip invocation via local experience and correct the docs that wrongly required a domain + AASA for it
