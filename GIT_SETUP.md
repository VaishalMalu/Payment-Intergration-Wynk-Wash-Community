# Git Setup Instructions

Follow these steps to create a new Git repository and push your code.

## Step 1: Initialize Git Repository

```bash
# Navigate to your project directory
cd C:\src\wynkcommunity

# Initialize git (if not already initialized)
git init

# Check current status
git status
```

## Step 2: Stage All Files

```bash
# Add all files to staging
git add .

# Verify what will be committed
git status
```

## Step 3: Create Initial Commit

```bash
# Commit with a descriptive message
git commit -m "Initial commit: WynkWash Community App Phase 1-3 complete

- Resident authentication with phone OTP
- Secretary/View-only login with credentials
- Profile completion with apartment search
- Database schema with 10 tables
- Session management
- All test cases passing"
```

## Step 4: Create GitHub Repository

### Option A: Using GitHub Website

1. Go to https://github.com/new
2. Repository name: `wynkwash-community-app` (or your preferred name)
3. Description: "Flutter app for managing car wash services in residential apartments"
4. Choose: Private (recommended) or Public
5. Do NOT initialize with README (we already have one)
6. Click "Create repository"

### Option B: Using GitHub CLI (if installed)

```bash
# Create private repository
gh repo create wynkwash-community-app --private --source=. --remote=origin

# Or create public repository
gh repo create wynkwash-community-app --public --source=. --remote=origin
```

## Step 5: Connect to Remote Repository

```bash
# Add remote origin (replace with your actual GitHub URL)
git remote add origin https://github.com/YOUR_USERNAME/wynkwash-community-app.git

# Verify remote was added
git remote -v
```

## Step 6: Push to GitHub

```bash
# Push to main branch
git push -u origin main

# If your default branch is 'master', use:
# git push -u origin master
```

## Step 7: Verify Upload

1. Go to your GitHub repository URL
2. Verify all files are uploaded
3. Check that README.md is displayed on the main page

## Common Issues & Solutions

### Issue: "fatal: not a git repository"
**Solution:** Run `git init` first

### Issue: "failed to push some refs"
**Solution:** 
```bash
# Pull first if repository has content
git pull origin main --allow-unrelated-histories

# Then push
git push -u origin main
```

### Issue: Authentication failed
**Solution:** 
- Use GitHub Personal Access Token instead of password
- Or set up SSH keys: https://docs.github.com/en/authentication/connecting-to-github-with-ssh

### Issue: .env file is committed
**Solution:**
```bash
# Remove from git but keep local file
git rm --cached .env

# Commit the removal
git commit -m "Remove .env from version control"

# Push
git push
```

## Future Commits

After making changes:

```bash
# Check what changed
git status

# Stage specific files
git add lib/auth/login_page.dart
git add lib/auth/verify_otp_page.dart

# Or stage all changes
git add .

# Commit with descriptive message
git commit -m "Fix: Update view login text visibility"

# Push to GitHub
git push
```

## Branch Strategy (Optional)

For team development:

```bash
# Create feature branch
git checkout -b feature/subscription-plans

# Make changes and commit
git add .
git commit -m "Add subscription plan selection screen"

# Push feature branch
git push -u origin feature/subscription-plans

# Create Pull Request on GitHub
# After review, merge to main
```

## Useful Git Commands

```bash
# View commit history
git log --oneline

# View changes before committing
git diff

# Undo last commit (keep changes)
git reset --soft HEAD~1

# Discard all local changes
git reset --hard HEAD

# Create and switch to new branch
git checkout -b branch-name

# Switch to existing branch
git checkout main

# Pull latest changes
git pull origin main

# View all branches
git branch -a
```

## Repository Settings (Recommended)

After pushing to GitHub:

1. **Add collaborators:** Settings → Collaborators
2. **Branch protection:** Settings → Branches → Add rule for `main`
   - Require pull request reviews
   - Require status checks to pass
3. **Add topics:** About section → Add topics: `flutter`, `supabase`, `mobile-app`, `car-wash`
4. **Add description:** "Flutter app for managing car wash services in residential apartments"
5. **Add website:** Your app's website or documentation URL

## Next Steps

After successful push:

1. ✅ Verify all files are on GitHub
2. ✅ Check README.md displays correctly
3. ✅ Ensure .env is NOT in the repository
4. ✅ Share repository URL with team
5. ✅ Set up CI/CD (optional)
6. ✅ Continue with Phase 4 development

---

**Note:** Always ensure sensitive data (API keys, passwords) are in .env and NOT committed to Git!
