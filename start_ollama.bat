@echo off
:: Windows 保留了 11336-11435 端口（Hyper-V），改用 11500
set OLLAMA_HOST=127.0.0.1:11500
echo Starting Ollama on port 11500...
"%LOCALAPPDATA%\Programs\Ollama\ollama.exe" serve
