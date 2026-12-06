# Chambers — OMEN Qwen4 update

December 5, 2026

Authoritative checkout: `/Users/cj/Projects/Chambers`, confirmed by Charles. Starting branch: `feature/charles-pro-mvp`; starting commit: `848bb35dfa31de8f9eaaa2cb99f0b010242a5eed`. Xcode app: `ChambersMobileBeta`, initially version 0.2.0, build 9. The subsequent visible-version update identifies this release as **0.3.0 (Build 10)**. Bundle identity and signing are preserved. See `VERSIONING.md` for the release workflow.

## Backup before source changes

The workspace permits reading, but not writing, the authoritative checkout's `.git` directory. Creating a branch in that directory failed before any source edits. A separate bare Git backup was then created from this exact repository, with branch `backup/omen-qwen4-2026-12-05` at the starting commit. Its complete history and backup branch are preserved in the verified bundle:

`logs/omen-qwen4-2026-12-05/Chambers-pre-qwen4.bundle`

The initial untracked files were also captured in `pre-existing-untracked.tar.gz` in that directory. Nothing was stashed, removed, committed, reset, or overwritten to prepare the working tree. The active branch is unchanged. To inspect recovery in a separate directory:

```sh
git clone --branch backup/omen-qwen4-2026-12-05 /Users/cj/Projects/Chambers/logs/omen-qwen4-2026-12-05/Chambers-pre-qwen4.bundle /tmp/Chambers-before-Qwen4
```

## Existing behavior and changes

| Area | Previously present | This update |
| --- | --- | --- |
| Models | Selected OMEN host, API-style detection and model probing; Qwen3 defaults | Live discovery, Law Assistant/Fast/Deep picker, known preset fallback, raw discovered models; stale OMEN defaults migrate to Law Assistant |
| Replies | Entire response downloaded before display; thinking removed afterward | `stream: true`, incremental AsyncBytes/SSE display, Stop, preserved partial replies, 360-second inference requests and 900-second session resource timeout |
| Thinking | Closed inline `<think>` blocks stripped from completed replies | Separate collapsible Thinking section; fragmented tags and unfinished thinking withheld from answer text, conversation history and speech |
| Images | Screenshot/photo attachment, JPEG content part | Correct MIME data URLs, persisted image bytes for follow-ups and relaunch, shared with every discovered vision preset |
| Documents | Local PDF brief intake and source verification | Separate chat attachment upload through Open WebUI, processing-status polling, persistent RAG file references; PDF/Word/RTF/text/Markdown, up to 50 MB |
| Voice | `SterlingVoiceClient` with sentence segmentation, prefetch, pause/stop and authenticated bridge requests | Final-answer-only Listen actions after stream completion, safe unfinished-think stripping, WAV signature/12 MB checks, private transport, read-only fallback to the original CharlesVoiceQA Keychain item |
| Mac | Independent academic intake executable | Additional Earl Grey Workspace window using the same shared chat, attachment, settings and voice implementation as iOS |

All private app traffic uses an ephemeral URLSession, `Cache-Control: no-store`, disabled cookies/cache, `VoiceQADenyRedirect`, and `TailnetEndpoint.validated` HTTPS `.ts.net` roots. Voice continues to send `X-Charles-Voice-Token`. Public legal-reporter requests retain their separate public transport.

The project file changes only the version and build values to 0.3.0 and 10. Bundle identifier, signing configuration, Keychain service/account definitions and legal archive implementation are unchanged. The original `dev.parallm.duo.studyqa.charlesvoice` / `mac-voice-bridge-token` item is only read if Chambers has no voice token; it is never rewritten or deleted. Existing conversation JSON decodes with the new optional fields. Interrupted stream checkpoints reopen as stopped partial replies. Changing a Brain preserves the thread and never writes Keychain.

## Routing and use

- OMEN root: `https://blessedbook3.taildf04a1.ts.net`.
- Discovery: direct Open WebUI `/api/models`, with compatible `/v1/models` fallback. An unavailable discovery endpoint leaves the verified presets usable; authentication failures remain visible.
- Default inference: `/greystone-router/api/chat/completions`. Fast and Law use `interactive`; Deep uses `specialist`. Turn off **Use OMEN priority routing**, then save settings, to use direct Open WebUI.
- Presets retain their server sampling, thinking and tool configuration. No `/no_think`, forced temperature or empty tools array overrides them. Deep receives at least 16,384 output tokens.
- Documents: direct Open WebUI `POST /api/v1/files/`, then `GET /api/v1/files/{id}/process/status` until `completed`; the chat request references the resulting file ID. The app does not contact port 5001 directly. Docling and embeddings stay server-configured.
- Voice: `/parallm-voice/v1/health` and `/parallm-voice/v1/speak`; a configured router-prefixed voice URL also works.
- Native Mac: open **File → Open Earl Grey Workspace** (Shift–Command–E), or use the new sidebar button. The existing academic intake window remains available.
- The Case Desk's local PDF import remains the source-verified legal archive workflow. Use **Attach** in **Ask Earl Grey** for OMEN document extraction and document chat.

## Verification

Final validation: **53 shared-client tests passed; 12 Mac tests passed; native Mac executable built; unsigned iOS Xcode build succeeded as 0.3.0 (Build 10).** The signed iOS build remains blocked by the unavailable development provisioning profile. The private OMEN DNS lookup was unavailable here. The initial feature-validation logs are in `logs/omen-qwen4-2026-12-05/`; the current versioned-build logs are in `logs/versioning-2026-12-05/`.

- Shared macOS/iOS module tests cover existing saved readings and policy gates, live model discovery, mode changes, incremental replies, cancellation/late updates, fragmented UTF-8 and thinking tags, old JSON, image/file persistence, pending/failed extraction, voice payloads, WAV rejection, no-store sessions, tailnet validation and redirect refusal.
- Native Mac executable builds with the shared workspace dependency; its existing archive/mirror and policy tests run separately.
- The iOS app is compiled with Xcode for generic iOS. `CODE_SIGNING_ALLOWED=NO` is used only for the validation invocation; no signing setting in the project is changed. A signed build cannot finish here because the existing development provisioning profile is unavailable to this environment.
- The project file is checked to confirm that only version/build settings changed; `ChambersKeychain.swift` remains byte-identical to its pre-edit version. No production app was launched and no saved conversation or legal archive was modified by testing; tests use temporary folders.
- The private OMEN hostname does not resolve from this execution environment. Live Qwen4 responses, Docling extraction quality and audible playback remain device smoke tests; mock API tests do not establish backend readiness.

## iPhone/Mac smoke tests

With Tailscale connected, use the OMEN root above in Chambers Settings and your existing Open WebUI access key. Keep the existing voice access key; confirm the voice address ends in `/parallm-voice`. On native Mac, open Earl Grey Workspace first.

| Test | Action | Expected result |
| --- | --- | --- |
| 1. Law streaming | Choose **Law Assistant**; ask “Explain negligence duty in three short paragraphs.” Then try a longer answer and press **Stop**. | Words appear before completion. Thinking, if emitted, is collapsible. Stop keeps the partial answer; reopening the saved thread retains it. |
| 2. Brain changes | In the same thread choose **Fast**; ask a follow-up. Choose **Deep**; ask it to analyze a harder hypothetical. | Thread and prior messages remain. Deep can take longer without the former short timeout. Refresh lists the live server models. |
| 3. Vision | Use **Photo** or **Attach** for an LSAT diagram or terminal screenshot; ask about a specific visible detail, then a follow-up. | Earl answers from the image. The attachment remains available after reopening the thread. |
| 4. PDF/Docling | Use **Attach** for a brief containing a table. Wait for “ready,” then request a summary and a specific table value. | Upload and server processing statuses appear before the file becomes ready. The answer uses the uploaded document. Confirm the OMEN Open WebUI logs identify Docling; verify quoted values against the source. |
| 5. Voice | Complete a reply containing a Thinking section, then tap **Listen**. Try pause/resume and Stop. | Only the visible final answer is spoken. Thinking never reaches speech. Voice health and playback use the existing token and authenticated private bridge. |

After these, relaunch Chambers and open a conversation and an existing legal brief to check continuity. For the signed iPhone build, select the existing team/profile in normal Xcode and build using the unchanged project settings.

Open WebUI API reference consulted: https://docs.openwebui.com/reference/api-endpoints/ (upload, asynchronous processing status and chat file references).
