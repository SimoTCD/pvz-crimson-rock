@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"

echo ============================================
echo   GitHub 自动同步 (pvz-crimson-rock)
echo ============================================
echo.

rem 用当前时间作为 commit message，无需手动填写改动说明
for /f "usebackq delims=" %%I in (`powershell -NoProfile -Command "Get-Date -Format 'yyyy-MM-dd HH:mm:ss'"`) do set "TS=%%I"
set "MSG=auto-sync %TS%"

echo [1/4] git add -A ...
git add -A
if errorlevel 1 goto :error

echo [2/4] git commit ...
git diff --cached --quiet
if errorlevel 1 (
    git commit -m "%MSG%"
    if errorlevel 1 goto :error
) else (
    echo   没有需要提交的改动，跳过 commit。
)

echo [3/4] git pull --rebase origin main ...
git pull --rebase origin main
if errorlevel 1 goto :error

echo [4/4] git push origin main ...
git push origin main
if errorlevel 1 goto :error

echo.
echo 同步完成！%MSG%
echo.
pause
exit /b 0

:error
echo.
echo 同步失败，请查看上方错误信息（网络 / 认证 / 合并冲突）。
echo.
pause
exit /b 1
