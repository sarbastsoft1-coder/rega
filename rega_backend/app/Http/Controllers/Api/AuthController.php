<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Middleware\EnsureUserIsActive;
use App\Models\CustomerAddress;
use App\Models\User;
use App\Services\CustomerPasswordResetService;
use App\Support\Totp;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

class AuthController extends Controller
{
    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'identifier' => ['nullable', 'string'],
            'phone' => ['nullable', 'string'],
            'email' => ['nullable', 'string'],
            'password' => ['required', 'string'],
            'role_filter' => ['nullable', 'string'],
            'device_name' => ['nullable', 'string'],
            'fcm_token' => ['nullable', 'string', 'max:2048'],
        ]);

        $loginValue = trim((string) ($validated['identifier'] ?? $validated['phone'] ?? $validated['email'] ?? ''));

        if ($loginValue === '') {
            return response()->json([
                'success' => false,
                'message' => 'ژمارەی مۆبایل یان ئیمەیڵ پێویستە.',
            ], 422);
        }

        $normalizedPhone = preg_replace('/\s+/', '', $loginValue) ?? $loginValue;
        $emailCandidate = strtolower($loginValue);

        $user = User::query()
            ->where(function ($q) use ($loginValue, $normalizedPhone, $emailCandidate) {
                $q->whereRaw('LOWER(email) = ?', [$emailCandidate])
                    ->orWhere('phone', $loginValue)
                    ->orWhere('phone', $normalizedPhone);
            })
            ->first();

        if (! $user || ! Hash::check($validated['password'], $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'زانیاری چوونە ژوورەوە هەڵەیە.',
            ], 401);
        }

        if (! $user->is_active) {
            return response()->json([
                'success' => false,
                'code' => 'account_blocked',
                'message' => 'هەژمارەکەت لەلایەن بەڕێوەبەرەوە بلۆک کراوە. تکایە پەیوەندی بە یارمەتی پشتگیری بکە لە ڕێگەی واتسئاپ.',
                'contact' => EnsureUserIsActive::supportContacts(),
            ], 403);
        }

        if (! empty($validated['role_filter'])) {
            $filter = $validated['role_filter'];
            $allowed = match ($filter) {
                'admin' => $user->isAdmin(),
                'vendor' => $user->isVendor(),
                'driver' => $user->isDriver(),
                'customer' => $user->isCustomer(),
                default => true,
            };

            if (! $allowed) {
                return response()->json([
                    'success' => false,
                    'message' => 'ئەم هەژمارە ڕێگەپێدراو نییە بۆ ئەم ئەپە.',
                ], 403);
            }
        }

        $loginUpdate = ['last_login_at' => now()];
        if (! empty($validated['fcm_token'])) {
            $loginUpdate['fcm_token'] = $validated['fcm_token'];
        }
        $user->update($loginUpdate);

        if ($user->isAdmin() && ! app()->environment('testing')) {
            return $this->beginAdminSecondFactor($user);
        }

        $token = $user->createToken($validated['device_name'] ?? 'rega-client', ['*'])->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'بە سەرکەوتوویی چوویتە ژوورەوە.',
            'data' => [
                'token' => $token,
                'user' => $this->loadUserRelations($user),
            ],
        ]);
    }

    public function register(Request $request): JsonResponse
    {
        if ($request->has('phone')) {
            $request->merge([
                'phone' => preg_replace('/\s+/', '', (string) $request->input('phone')),
            ]);
        }

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'phone' => ['required', 'string', 'max:30', 'unique:users,phone'],
            'email' => ['nullable', 'email', 'max:150', 'unique:users,email'],
            'password' => ['required', 'string', 'min:8', 'max:120'],
            'language' => ['nullable', 'string', 'in:ku,ar,en'],
            'neighborhood_id' => ['nullable', 'exists:neighborhoods,id'],
            'address' => ['nullable', 'string', 'max:255'],
        ]);

        $user = User::create([
            'name' => $validated['name'],
            'phone' => $validated['phone'],
            'email' => $validated['email'] ?? null,
            'password' => $validated['password'],
            'role' => 'customer',
            'language' => $validated['language'] ?? 'ku',
            'is_active' => true,
            'last_login_at' => now(),
        ]);

        if (! empty($validated['address']) || ! empty($validated['neighborhood_id'])) {
            CustomerAddress::create([
                'user_id' => $user->id,
                'neighborhood_id' => $validated['neighborhood_id'] ?? null,
                'label' => 'ماڵەوە',
                'address_line' => $validated['address'] ?? 'کەلار',
                'is_default' => true,
            ]);
        }

        $token = $user->createToken('rega-customer')->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'هەژمارەکەت بە سەرکەوتوویی دروستکرا.',
            'data' => [
                'token' => $token,
                'user' => $this->loadUserRelations($user),
            ],
        ], 201);
    }

    public function me(Request $request): JsonResponse
    {
        $user = $request->user();
        if ($user && ! $user->is_active) {
            $user->tokens()->delete();

            return response()->json([
                'success' => false,
                'code' => 'account_blocked',
                'message' => 'هەژمارەکەت لەلایەن بەڕێوەبەرەوە بلۆک کراوە. تکایە پەیوەندی بە یارمەتی پشتگیری بکە لە ڕێگەی واتسئاپ.',
                'contact' => EnsureUserIsActive::supportContacts(),
            ], 403);
        }

        return response()->json([
            'success' => true,
            'data' => $this->loadUserRelations($user),
        ]);
    }

    public function updateProfile(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $validated = $request->validate([
            'name' => ['sometimes', 'string', 'max:120'],
            'phone' => ['sometimes', 'string', 'max:30', 'unique:users,phone,' . $user->id],
            'email' => ['nullable', 'email', 'max:150', 'unique:users,email,' . $user->id],
            'language' => ['sometimes', 'string', 'in:ku,ar,en'],
            'avatar_url' => ['nullable', 'string', 'max:500'],
            'fcm_token' => ['nullable', 'string', 'max:2048'],
        ]);

        $user->update($validated);

        return response()->json([
            'success' => true,
            'message' => 'زانیاری پڕۆفایل نوێکرایەوە.',
            'data' => $this->loadUserRelations($user->fresh()),
        ]);
    }

    public function changePassword(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $validated = $request->validate([
            'current_password' => ['required', 'string'],
            'new_password' => ['required', 'string', 'min:8'],
        ]);

        if (! Hash::check($validated['current_password'], $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'وشەی نهێنی ئێستا هەڵەیە.',
            ], 422);
        }

        $user->update(['password' => $validated['new_password']]);
        $currentId = $user->currentAccessToken()?->id;
        $user->tokens()->when($currentId, fn ($q) => $q->where('id', '!=', $currentId))->delete();

        return response()->json([
            'success' => true,
            'message' => 'وشەی نهێنی بە سەرکەوتوویی گۆڕدرا.',
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()?->currentAccessToken()?->delete();

        return response()->json([
            'success' => true,
            'message' => 'چوویتە دەرەوە لە هەژمار.',
        ]);
    }

    public function requestPasswordResetOtp(Request $request, CustomerPasswordResetService $reset): JsonResponse
    {
        $validated = $request->validate([
            'phone' => ['required', 'string', 'max:30'],
        ]);

        $result = $reset->requestOtp($validated['phone']);
        $data = [
            'expires_in' => $result['expires_in'] ?? null,
        ];
        if (isset($result['debug_otp'])) {
            $data['debug_otp'] = $result['debug_otp'];
        }

        return response()->json([
            'success' => (bool) ($result['ok'] ?? false),
            'message' => $result['message'] ?? '',
            'data' => $data,
        ], (int) ($result['status'] ?? 500));
    }

    public function resetPasswordWithOtp(Request $request, CustomerPasswordResetService $reset): JsonResponse
    {
        $validated = $request->validate([
            'phone' => ['required', 'string', 'max:30'],
            'otp' => ['required', 'string', 'max:12'],
            'new_password' => ['required', 'string', 'min:8'],
        ]);

        $result = $reset->resetWithOtp(
            $validated['phone'],
            $validated['otp'],
            $validated['new_password'],
        );

        return response()->json([
            'success' => (bool) ($result['ok'] ?? false),
            'message' => $result['message'] ?? '',
        ], (int) ($result['status'] ?? 500));
    }

    public function verifyAdminSecondFactor(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'challenge_id' => ['required', 'string', 'max:80'],
            'code' => ['required', 'string', 'max:12'],
        ]);

        $userId = Cache::pull('admin-2fa:'.$validated['challenge_id']);
        $user = $userId ? User::query()->find($userId) : null;
        if (! $user || ! $user->isAdmin() || ! $user->totp_confirmed_at) {
            return response()->json([
                'success' => false,
                'message' => 'کۆدەکە بەسەرچووە. دووبارە بچۆ ژوورەوە.',
            ], 401);
        }

        if (! Totp::verify((string) $user->totp_secret, $validated['code'])) {
            return response()->json([
                'success' => false,
                'message' => 'کۆدی دوو هەنگاوەکە هەڵەیە.',
            ], 422);
        }

        $token = $user->createToken('rega-admin', ['*'])->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'بە سەرکەوتوویی چوویتە ژوورەوە.',
            'data' => [
                'token' => $token,
                'user' => $this->loadUserRelations($user),
            ],
        ]);
    }

    public function confirmAdminSecondFactor(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $token = $user->currentAccessToken();
        if (! $user->isAdmin() || ! $token || ! $token->can('admin-2fa-setup')) {
            return response()->json([
                'success' => false,
                'message' => 'ڕێگەپێدان نییە.',
            ], 403);
        }

        $validated = $request->validate([
            'code' => ['required', 'string', 'max:12'],
        ]);

        if (! Totp::verify((string) $user->totp_secret, $validated['code'])) {
            return response()->json([
                'success' => false,
                'message' => 'کۆدەکە لە ئەپەکەی پشتڕاستکردنەوە هەڵەیە.',
            ], 422);
        }

        $user->forceFill(['totp_confirmed_at' => now()])->save();
        $user->tokens()->delete();
        $full = $user->createToken('rega-admin', ['*'])->plainTextToken;

        return response()->json([
            'success' => true,
            'message' => 'دوو هەنگاوەکە چالاک کرا.',
            'data' => [
                'token' => $full,
                'user' => $this->loadUserRelations($user),
            ],
        ]);
    }

    private function beginAdminSecondFactor(User $user): JsonResponse
    {
        if (! $user->totp_confirmed_at) {
            if (! $user->totp_secret) {
                $user->forceFill(['totp_secret' => Totp::generateSecret()])->save();
            }
            $pending = $user->createToken('admin-2fa-setup', ['admin-2fa-setup'])->plainTextToken;
            $account = $user->email ?: $user->phone ?: ('admin-'.$user->id);

            return response()->json([
                'success' => true,
                'message' => 'ئەم هەژمارە پێویستی بە کۆدی دوو هەنگاو هەیە.',
                'data' => [
                    'two_factor' => 'setup',
                    'pending_token' => $pending,
                    'otp_secret' => $user->totp_secret,
                    'otpauth' => Totp::provisioningUri((string) $user->totp_secret, (string) $account),
                    'user' => $this->loadUserRelations($user),
                ],
            ]);
        }

        $challenge = Str::random(40);
        Cache::put('admin-2fa:'.$challenge, $user->id, 180);

        return response()->json([
            'success' => true,
            'message' => 'کۆدی دوو هەنگاو بنووسە.',
            'data' => [
                'two_factor' => 'code',
                'challenge_id' => $challenge,
                'user' => $this->loadUserRelations($user),
            ],
        ]);
    }

    private function loadUserRelations(User $user): User
    {
        $user->load([
            'driverProfile.documents',
            'addresses.neighborhood',
        ]);

        // Same selection as VendorAppController::resolveStore — keeps login
        // payload aligned with the store the vendor app reads/writes.
        if ($user->isVendor()) {
            $store = $user->resolveOwnedStore();
            if ($store) {
                $store->loadMissing(['category', 'neighborhood']);
            }
            $user->setRelation('ownedStore', $store);
        } else {
            $user->load(['ownedStore.category', 'ownedStore.neighborhood']);
        }

        return $user;
    }
}

