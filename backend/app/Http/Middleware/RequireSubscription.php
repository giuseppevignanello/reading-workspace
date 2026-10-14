<?php

namespace App\Http\Middleware;

use App\Services\SubscriptionAccess;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RequireSubscription
{
    public function handle(Request $request, Closure $next): Response
    {
        $entitlement = app(SubscriptionAccess::class)->snapshot($request->user());
        if (! $entitlement['active']) {
            return response()->json(['code' => 'subscription_required', 'message' => 'An active cloud subscription or trial is required. Your local workspace remains free.', 'entitlement' => $entitlement], 402);
        }

        return $next($request);
    }
}
