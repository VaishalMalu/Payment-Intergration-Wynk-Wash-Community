# Deploy WynkWash payment edge functions to Supabase
# Requires: supabase login (once) OR SUPABASE_ACCESS_TOKEN env var

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot\..

$projectRef = 'yvxlyfmjlvlkbznxitpt'

if (-not $env:SUPABASE_ACCESS_TOKEN) {
    $tokenPath = Join-Path $env:USERPROFILE '.supabase\access-token'
    if (Test-Path $tokenPath) {
        $env:SUPABASE_ACCESS_TOKEN = Get-Content $tokenPath -Raw
    }
}

if (-not $env:SUPABASE_ACCESS_TOKEN) {
    Write-Host 'Supabase not logged in. Run: supabase login' -ForegroundColor Yellow
    Write-Host 'Or set SUPABASE_ACCESS_TOKEN from https://supabase.com/dashboard/account/tokens'
    exit 1
}

Write-Host 'Linking project...'
supabase link --project-ref $projectRef

Write-Host 'Setting Razorpay secrets (from .env if present)...'
$envFile = Join-Path $PSScriptRoot '..\.env'
if (Test-Path $envFile) {
    Get-Content $envFile | ForEach-Object {
        if ($_ -match '^\s*([^#=]+)=(.*)$') {
            $name = $matches[1].Trim()
            $value = $matches[2].Trim()
            Set-Item -Path "env:$name" -Value $value
        }
    }
}

$razorpayId = $env:RAZORPAY_KEY_ID
$razorpaySecret = $env:RAZORPAY_KEY_SECRET
$webhookSecret = $env:RAZORPAY_WEBHOOK_SECRET

if ($razorpayId -and $razorpaySecret) {
    $secretArgs = @(
        "RAZORPAY_KEY_ID=$razorpayId",
        "RAZORPAY_KEY_SECRET=$razorpaySecret"
    )
    if ($webhookSecret) { $secretArgs += "RAZORPAY_WEBHOOK_SECRET=$webhookSecret" }
    supabase secrets set @secretArgs --project-ref $projectRef
} else {
    Write-Host 'RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET not in .env — set manually:' -ForegroundColor Yellow
    Write-Host '  supabase secrets set RAZORPAY_KEY_ID=rzp_test_xxx RAZORPAY_KEY_SECRET=xxx --project-ref' $projectRef
}

$functions = @(
    'create-payment-order',
    'verify-payment',
    'payment-history',
    'subscription-status',
    'payment-webhook',
    'refund-handler'
)

foreach ($fn in $functions) {
    Write-Host "Deploying $fn..."
    supabase functions deploy $fn --project-ref $projectRef
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host ''
Write-Host 'All payment edge functions deployed.' -ForegroundColor Green
Write-Host 'Webhook URL: https://yvxlyfmjlvlkbznxitpt.supabase.co/functions/v1/payment-webhook'
