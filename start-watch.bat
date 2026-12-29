@echo off
set BIRB_NOTIFY=1
chcp 65001 >nul
title Birb
node "%~dp0watch.js"
pause
