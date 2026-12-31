@echo off
chcp 65001 >nul
title Birb 自動領增益
node "%~dp0contract-auto.js"
pause
