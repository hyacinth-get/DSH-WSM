# Starry Sky Study Bot

A small, local-first AI chat and study companion for Windows. The chat page is served by a local PowerShell server, so provider credentials stay on the server and never enter browser code. Conversations are saved in this browser on this device.

## Get started

1. Install Windows PowerShell 5.1 or PowerShell 7.
2. Copy `.env.example` to `.env` and set `AI_API_KEY` to an API key from your model provider.
3. From this folder, run `.\server.ps1` in PowerShell. If script execution is blocked, run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` in that PowerShell window first; this applies only to that window.
4. Open [http://127.0.0.1:8765](http://127.0.0.1:8765) in your browser.

The default provider is OpenAI's chat completions API with the `gpt-4o-mini` model. API usage may incur provider charges. To use another OpenAI-compatible provider, set `AI_BASE_URL` to its chat completions URL and `AI_MODEL` to a model available to your account. Keep `.env` private; it is excluded from Git.

Without an API key the app still opens, but chat requests show setup instructions instead of contacting a provider. The server listens only on `127.0.0.1`; use `PORT` in `.env` to select another local port.

## Study tools

Choose **Explain**, **Quiz**, or **Flashcards** before sending a prompt, or use one of the suggestion cards on the welcome screen. Quiz mode asks one question at a time; flashcards let you try before revealing answers. **New conversation** clears the current chat. Conversation history remains in browser local storage until cleared there.

## Tests

Run the focused checks from PowerShell:

```powershell
.\tests\run-tests.ps1
```
