#!/usr/bin/env python3
"""Single source of truth for the ClipDrop Phase-1 fix-list.

Every item is one finding consolidated from the external panel's VERIFY docs
(codex gpt-5.5, claude opus, claude fable — served at
/trackers/static/clipdrop_verify_{codex,opus,fable}.md, read 2026-08-02). Each
item records:
  - id / title            : stable handle + one-line summary
  - files                 : the file(s) the fix lives in
  - panel                 : which reviewer(s) raised it (traceability)
  - correct_fix           : the panel's OWN stated proper fix (not my paraphrase-opinion)
  - check(root) -> (ok, detail) : a deterministic, grep-level assertion that the
                            proper fix is PRESENT. This is the machine gate that
                            build_fix_list.py renders and verify_fixes.py runs.

The check is a floor (is the construct present?), NOT a substitute for codex's
independent propriety judgement — the pipeline runs both.
"""
import os

R = "tools/reference_receiver.py"
M = "tools/mimic_sender.py"
T = "tools/test_protocol.py"
P = "docs/PROTOCOL.md"


def _read(root, rel):
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        return f.read()


def _all(root, rel, *needles):
    """True iff every needle is present in file rel."""
    txt = _read(root, rel)
    missing = [n for n in needles if n not in txt]
    return (not missing, "" if not missing else f"{rel} missing: {missing}")


def _any(root, rel, *needles):
    txt = _read(root, rel)
    hit = [n for n in needles if n in txt]
    return (bool(hit), "" if hit else f"{rel} has none of: {list(needles)}")


def _combine(*results):
    details = [d for ok, d in results if not ok]
    return (not details, "; ".join(details))


FIXES = [
    dict(
        id="FIX-1", title="Atomic temp-file write + rename + partial-file cleanup",
        files=[R, P], panel="codex C2 / opus C2 / fable #1 (High)",
        correct_fix="Stream to `path+'.part'` (or tempfile in out_dir); `os.replace(tmp, path)` "
                    "ONLY after exactly `size` bytes; `os.unlink(tmp)` on any error. Make it "
                    "normative in PROTOCOL.md so Android inherits it. A truncated transfer must "
                    "leave NO file under the real name.",
        check=lambda root: _combine(
            _all(root, R, '.part', 'os.replace(', 'os.unlink('),
            _any(root, P, 'atomically rename', 'atomic'),
        ),
    ),
    dict(
        id="FIX-2", title="Reject bool as size (Python bool is an int subclass)",
        files=[R], panel="fable #2",
        correct_fix="`if not isinstance(size, int) or isinstance(size, bool) or size<0 or size>MAX`: "
                    "reject — else `\"size\": true` passes and reads 1 byte.",
        check=lambda root: _all(root, R, 'isinstance(size, bool)'),
    ),
    dict(
        id="FIX-3", title="Max file-count cap per session (disk-fill guard)",
        files=[R, P], panel="codex C4 / opus C1 / fable #2",
        correct_fix="Bound the number of files per session (MAX_FILES); reject beyond it. Document "
                    "the cap in PROTOCOL.md Limits.",
        check=lambda root: _combine(
            _all(root, R, 'MAX_FILES'),
            _any(root, P, '10000', 'file'),
        ),
    ),
    dict(
        id="FIX-4", title="Full META validation: index ordering + count stability + mime/name limits",
        files=[R, P], panel="codex C4 / opus C4 / fable #3",
        correct_fix="Track expected count + next index; enforce integer index/count, 0<=index<count, "
                    "monotonic index, stable count, DONE after exactly count files; validate/limit "
                    "mime and name length. OR explicitly document index/count as advisory AND still "
                    "bound name/mime length. Make the rule normative in PROTOCOL.md.",
        check=lambda root: _combine(
            _any(root, R, 'next_index', 'expected_count', 'monotonic', 'index !=', 'last_index'),
            _any(root, P, 'index', 'count'),
            _any(root, R, 'MAX_NAME', '255'),
            # codex re-verify: name must be TYPE-validated (a JSON array/number must be rejected,
            # not str()'d) — require an explicit isinstance guard on the name field.
            _any(root, R, 'isinstance(meta.get("name"', "isinstance(meta.get('name'",
                 'isinstance(raw_name', 'isinstance(name_field'),
        ),
    ),
    dict(
        id="FIX-5", title="Strict filename normalization (control chars, backslash, length, fallback)",
        files=[R, P], panel="codex C5 / fable #4",
        correct_fix="Strip control chars + NUL, treat `\\\\` as separator, basename, cap encoded "
                    "length <=255 bytes, empty/./.. -> generated name, de-dupe. Doc states receiver "
                    "MAY replace the name.",
        check=lambda root: _combine(
            _all(root, R, 'basename', 'MAX_NAME'),
            _any(root, R, 'replace("\\\\"', "replace('\\\\'", 'replace("\\\\", "/")'),
            _any(root, R, '>= " "', ">= ' '", 'c >= ', 'category(c)', '"Cc"', "'Cc'"),
            _any(root, P, 'basename'),
            # codex re-verify: the 255 cap must be measured in UTF-8 BYTES (not str chars) and must
            # not split a code point — require encode()-based truncation, not `name[:255]`.
            _any(root, R, 'encode("utf-8")[:', ".encode()[:", 'encode("utf-8")[: MAX_NAME',
                 'encode("utf-8")[:MAX_NAME'),
        ),
    ),
    dict(
        id="FIX-6", title="Test readiness via stderr 'listening' line, not a dummy connection",
        files=[T], panel="codex C6 / opus C6 / fable #8",
        correct_fix="Have the receiver print a 'listening' line to stderr and the harness block on "
                    "it (or the sender retry-connect) — do NOT open a throwaway TCP connection the "
                    "receiver logs as a failed transfer.",
        check=lambda root: _combine(
            _all(root, T, 'listening', 'stderr'),
            (lambda r: (r[0], r[1]))(( 'create_connection' not in _read(root, T),
                                       f"{T} still opens a throwaway create_connection probe")),
        ),
    ),
    dict(
        id="FIX-7", title="Test cleanup: try/finally, terminate+wait+kill, unconditional rmtree",
        files=[T], panel="codex C7 / opus C7 / fable #9",
        correct_fix="Wrap the body in try/finally that terminate()+wait(timeout)+kill()s every "
                    "started receiver and rmtree(work, ignore_errors=True) UNCONDITIONALLY — no "
                    "leaked processes/temp dirs on any early return or exception.",
        check=lambda root: _all(root, T, 'finally', 'terminate(', 'wait(timeout', 'kill(', 'rmtree'),
    ),
    dict(
        id="FIX-8", title="Sender transmits exactly `size` bytes (not read-to-EOF)",
        files=[M], panel="fable #6",
        correct_fix="Track `remaining=size`; read min(CHUNK, remaining); stop at size even if the "
                    "file grew; error if EOF before size. The mimic is the Swift template, so it "
                    "must honor the contract it documents.",
        check=lambda root: _all(root, M, 'remaining', 'min(CHUNK, remaining)', 'shrank'),
    ),
    dict(
        id="FIX-9", title="Sender's recv_frame enforces MAX_CTRL too ('both sides enforce')",
        files=[M], panel="fable #7",
        correct_fix="Add `if n > 64*1024: raise` to the mimic's recv_frame — the reference sender "
                    "(and the Swift copied from it) must not violate the doc's own Limits line.",
        check=lambda root: _all(root, M, 'control frame too large'),
    ),
    dict(
        id="FIX-10", title="Zero-file session test case (HELLO -> DONE, no files)",
        files=[T], panel="codex / opus / fable #5",
        correct_fix="Add a third test case: HELLO then DONE with zero files, assert OK — the path "
                    "the Android receiver hits when the user deselects everything.",
        check=lambda root: _combine(
            _any(root, T, 'zero-file', 'zero file'),
            _any(root, T, 'code, [])', 'code, list()', ', [])'),
        ),
    ),
    dict(
        id="FIX-11", title="Constant-time code compare + brute-force note",
        files=[R, P], panel="fable #10",
        correct_fix="Use hmac.compare_digest for the code check (done), AND either close after N bad "
                    "HELLOs or record in PROTOCOL.md that v0 does not rate-limit the 10^6 code space.",
        check=lambda root: _combine(
            _all(root, R, 'compare_digest'),
            _any(root, R, 'bad_hello', 'attempts', 'MAX_BAD') if False else
            (lambda a, b: (a[0] or b[0], "" if (a[0] or b[0]) else
                           "no brute-force limit in code and no note in PROTOCOL.md"))(
                _any(root, R, 'bad_hello', 'attempts', 'MAX_BAD'),
                _any(root, P, 'brute', 'rate-limit', 'rate limit', 'code space')),
        ),
    ),
    dict(
        id="FIX-12", title="Auth test drives the REAL bad-code path; drop dead --reject-code harness use",
        files=[T], panel="codex / opus O1 / fable minor",
        correct_fix="The reject test must start the receiver with the CORRECT code and send a wrong "
                    "one (exercising the real hmac compare), not the --reject-code short-circuit; the "
                    "unused reject harness param should go.",
        check=lambda root: _combine(
            _any(root, T, '"000000"', "'000000'"),
            (lambda r: r)(( 'reject=True' not in _read(root, T),
                            f"{T} still starts a receiver with reject=True for the auth test")),
        ),
    ),
    dict(
        id="FIX-13", title="v0 integrity: sha256 in META, or an explicit recorded no-integrity decision",
        files=[P], panel="codex C3 / opus C3 / fable #11",
        correct_fix="Either pull per-file sha256 into v0 META + a FILE_OK ack, OR record one explicit "
                    "sentence in PROTOCOL.md that v0 has no integrity check, accepted because "
                    "TCP + trusted single-shot LAN transfer.",
        check=lambda root: _combine(
            _any(root, P, 'sha256', 'integrity'),
            _any(root, P, 'v0', 'v1'),
        ),
    ),
]
