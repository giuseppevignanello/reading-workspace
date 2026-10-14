<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void {}

    public function boot(): void
    {
        foreach (['workspace' => 120, 'captures' => 20, 'uploads' => 20, 'retries' => 10, 'sync' => 20, 'ai' => 10, 'auth-login' => 10, 'auth-register' => 5] as $name => $limit) {
            RateLimiter::for($name, fn (Request $request) => Limit::perMinute($limit)->by((string) ($request->user()?->id ?? $request->ip())));
        }
    }
}
