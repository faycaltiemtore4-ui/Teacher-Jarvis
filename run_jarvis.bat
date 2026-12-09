@echo off
set /p GROQ_API_KEY=<groq_key.txt
flutter run --dart-define=GROQ_API_KEY=%GROQ_API_KEY%