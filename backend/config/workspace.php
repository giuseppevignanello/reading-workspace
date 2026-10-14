<?php

return [
    'cloud_retention_days' => (int) env('CLOUD_RETENTION_DAYS', 90),
    'billing' => ['webhook_secret' => env('BILLING_WEBHOOK_SECRET'), 'manage_url' => env('BILLING_MANAGE_URL'), 'stripe_secret' => env('STRIPE_SECRET'), 'stripe_webhook_secret' => env('STRIPE_WEBHOOK_SECRET'), 'stripe_price' => env('STRIPE_PRICE_ID'), 'web_url' => env('BILLING_WEB_URL'), 'trial_days' => (int) env('STRIPE_TRIAL_DAYS', 0), 'revenuecat_secret' => env('REVENUECAT_SECRET_API_KEY'), 'revenuecat_webhook_secret' => env('REVENUECAT_WEBHOOK_SECRET'), 'revenuecat_entitlement' => env('REVENUECAT_ENTITLEMENT', 'premium')],
    'telemetry_enabled' => (bool) env('TELEMETRY_ENABLED', true),
    'max_file_kb' => (int) env('WORKSPACE_MAX_FILE_KB', 20480),
    'storage_disk' => env('WORKSPACE_STORAGE_DISK', 'local'),
    'ai' => ['enabled' => (bool) env('AI_ENABLED', false), 'provider' => env('AI_PROVIDER', 'disabled'), 'base_url' => env('AI_BASE_URL', ''), 'key' => env('AI_API_KEY', ''), 'model' => env('AI_MODEL', ''), 'policy_approved' => (bool) env('AI_POLICY_APPROVED', false), 'monthly_requests' => (int) env('AI_MONTHLY_REQUESTS', 30)],
];
