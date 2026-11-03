@echo off
node "%~dp0shim.js" "%~dp0..\dest\ai.js" 2>> "%~dp0bot_stderr.log"
