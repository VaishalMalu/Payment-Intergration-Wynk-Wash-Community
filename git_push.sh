#!/bin/bash
# Quick script to push WynkWash Community App to GitHub

echo "🚀 WynkWash Community App - Git Push Script"
echo "============================================"
echo ""

# Check if git is initialized
if [ ! -d .git ]; then
    echo "📦 Initializing Git repository..."
    git init
fi

# Stage all files
echo "📝 Staging all files..."
git add .

# Show status
echo ""
echo "📊 Git Status:"
git status --short

# Commit
echo ""
echo "💾 Creating commit..."
git commit -m "Initial commit: WynkWash Community App Phase 1-3 complete

Features:
- Resident authentication with phone OTP
- Secretary/View-only login with credentials  
- Profile completion with apartment search
- Database schema with 10 tables
- Session management
- All test cases passing

Tech Stack:
- Flutter 3.x
- Supabase (PostgreSQL + Edge Functions)
- Token-based authentication"

# Check if remote exists
if ! git remote | grep -q origin; then
    echo ""
    echo "⚠️  No remote repository configured!"
    echo ""
    echo "Please create a GitHub repository and run:"
    echo "git remote add origin https://github.com/YOUR_USERNAME/wynkwash-community-app.git"
    echo "git push -u origin main"
    exit 1
fi

# Push to remote
echo ""
echo "🚀 Pushing to GitHub..."
git push -u origin main

echo ""
echo "✅ Done! Your code is now on GitHub."
echo ""
echo "Next steps:"
echo "1. Visit your GitHub repository"
echo "2. Verify all files are uploaded"
echo "3. Check that .env is NOT in the repository"
echo "4. Share the repository URL with your team"
