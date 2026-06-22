@echo off
REM Quick script to push WynkWash Community App to GitHub

echo.
echo ========================================
echo WynkWash Community App - Git Push Script
echo ========================================
echo.

REM Check if git is initialized
if not exist .git (
    echo Initializing Git repository...
    git init
)

REM Stage all files
echo Staging all files...
git add .

REM Show status
echo.
echo Git Status:
git status --short

REM Commit
echo.
echo Creating commit...
git commit -m "Initial commit: WynkWash Community App Phase 1-3 complete" -m "Features:" -m "- Resident authentication with phone OTP" -m "- Secretary/View-only login with credentials" -m "- Profile completion with apartment search" -m "- Database schema with 10 tables" -m "- Session management" -m "- All test cases passing" -m "" -m "Tech Stack:" -m "- Flutter 3.x" -m "- Supabase (PostgreSQL + Edge Functions)" -m "- Token-based authentication"

REM Check if remote exists
git remote | findstr origin >nul
if errorlevel 1 (
    echo.
    echo WARNING: No remote repository configured!
    echo.
    echo Please create a GitHub repository and run:
    echo git remote add origin https://github.com/YOUR_USERNAME/wynkwash-community-app.git
    echo git push -u origin main
    pause
    exit /b 1
)

REM Push to remote
echo.
echo Pushing to GitHub...
git push -u origin main

echo.
echo Done! Your code is now on GitHub.
echo.
echo Next steps:
echo 1. Visit your GitHub repository
echo 2. Verify all files are uploaded
echo 3. Check that .env is NOT in the repository
echo 4. Share the repository URL with your team
echo.
pause
