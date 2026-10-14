<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Services\SubscriptionAccess;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\Rules\Password;
use Laravel\Sanctum\PersonalAccessToken;

class AuthController extends Controller
{
    public function register(Request $r)
    {
        $data = $r->validate(['name' => 'required|string|max:100', 'email' => 'required|email|max:255|unique:users', 'password' => ['required', 'confirmed', Password::min(12)->letters()->numbers()], 'client' => 'sometimes|in:web,mobile']);
        $u = User::create($data);

        return $this->session($r, $u, 201);
    }

    public function login(Request $r)
    {
        $data = $r->validate(['email' => 'required|email', 'password' => 'required|string', 'client' => 'sometimes|in:web,mobile']);
        $u = User::where('email', $data['email'])->first();
        if (! $u || ! Hash::check($data['password'], $u->password)) {
            abort(422, 'Invalid email or password.');
        }

        return $this->session($r, $u);
    }

    private function session(Request $r, User $u, int $status = 200)
    {
        if ($r->input('client') === 'mobile') {
            return response()->json(['user' => $u->toArray() + ['entitlement' => app(SubscriptionAccess::class)->snapshot($u)], 'token' => $u->createToken('mobile', ['*'], now()->addDays(30))->plainTextToken], $status);
        }Auth::guard('web')->login($u);
        $r->session()->regenerate();

        return response()->json(['user' => $u->toArray() + ['entitlement' => app(SubscriptionAccess::class)->snapshot($u)]], $status);
    }

    public function logout(Request $r)
    {
        $token = $r->user()->currentAccessToken();
        if ($token instanceof PersonalAccessToken) {
            $token->delete();
        } else {
            Auth::guard('web')->logout();
            $r->session()->invalidate();
            $r->session()->regenerateToken();
        }

        return response()->noContent();
    }

    public function me(Request $r)
    {
        return $r->user()->toArray() + ['entitlement' => app(SubscriptionAccess::class)->snapshot($r->user())];
    }

    public function update(Request $r)
    {
        $data = $r->validate(['name' => 'sometimes|string|max:100', 'locale' => 'sometimes|string|max:20', 'ai_consent' => 'sometimes|boolean']);
        $r->user()->forceFill($data)->save();

        return $r->user()->toArray() + ['entitlement' => app(SubscriptionAccess::class)->snapshot($r->user())];
    }
}
