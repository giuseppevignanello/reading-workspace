<?php

return [
    'telemetry_enabled' => (bool) env('TELEMETRY_ENABLED', true),
    'max_file_kb' => (int) env('WORKSPACE_MAX_FILE_KB', 20480),
    'storage_disk' => env('WORKSPACE_STORAGE_DISK', 'local'),
    'ai' => ['enabled' => (bool) env('AI_ENABLED', false), 'provider' => env('AI_PROVIDER', 'disabled'), 'base_url' => env('AI_BASE_URL', ''), 'key' => env('AI_API_KEY', ''), 'model' => env('AI_MODEL', ''), 'policy_approved' => (bool) env('AI_POLICY_APPROVED', false), 'monthly_requests' => (int) env('AI_MONTHLY_REQUESTS', 30)],
];
