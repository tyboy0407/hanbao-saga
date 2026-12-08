@echo off
chcp 65001 >nul
title 憨包戰紀 卡牌工作室
cd /d "%~dp0"
set "PY=python"
python --version >nul 2>&1 || set "PY=%USERPROFILE%\miniconda3\python.exe"
"%PY%" --version >nul 2>&1 || (
  echo 找不到 Python，沒辦法開啟卡牌工作室。
  echo 請把這個訊息告訴 Claude。
  pause
  exit /b 1
)
"%PY%" tools\studio\server.py
if errorlevel 1 pause
