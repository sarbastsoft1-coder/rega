<?php

namespace App\Services;

use App\Models\User;
use App\Support\SecurePassword;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Throwable;

/**
 * Customer-only WhatsApp OTP login (request + verify).
 * OTP hashes live in Laravel Cache — same pattern as password-reset OTP.
 */
class CustomerWhatsAppOtpService
{
    private const OTP_TTL_SECONDS = 600;

    private const COOLDOWN_SECONDS = 60;

    private const MAX_VERIFY_ATTEMPTS = 5;

    public function __construct(
        private readonly WhatsAppCloudService $whatsapp,
    ) {
    }

    public function requestOtp(string $rawPhone): array
    {
        $phone = $this->normalizeLocalPhone($rawPhone);
        if ($phone === null) {
            return [
                'ok' => false,
                'status' => 422,
                'message' => 'ژمارەی مۆبایل نادروستە — فۆرماتی عێراقی: 0750 000 0000',
            ];
        }

        $existing = User::query()->where('phone', $phone)->first();
        if ($existing && ! $existing->is_active) {
            return [
                'ok' => false,
                'status' => 403,
                'message' => 'هەژمارەکەت لەلایەن بەڕێوەبەرەوە بلۆک کراوە. تکایە پەیوەندی بە پشتگیری بکە.',
            ];
        }

        if ($existing && ! $existing->isCustomer()) {
            return [
                'ok' => false,
                'status' => 403,
                'message' => 'چوونەژوورەوە بە واتسئاپ تەنها بۆ هەژماری کڕیارە.',
            ];
        }

        $cooldownKey = $this->cooldownCacheKey($phone);
        if (Cache::has($cooldownKey)) {
            return [
                'ok' => false,
                'status' => 429,
                'message' => 'تکایە چەند چرکەیەک چاوەڕێ بکە پێش داواکردنی کۆدی نوێ.',
            ];
        }

        $otp = (string) random_int(100000, 999999);
        Cache::put($this->otpCacheKey($phone), [
            'otp_hash' => Hash::make($otp),
            'attempts' => 0,
        ], self::OTP_TTL_SECONDS);
        Cache::put($cooldownKey, true, self::COOLDOWN_SECONDS);

        try {
            $this->whatsapp->sendLoginOtpTemplate($phone, $otp);
        } catch (Throwable $e) {
            Cache::forget($this->otpCacheKey($phone));
            Cache::forget($cooldownKey);

            // Local/debug without Meta credentials: still stash OTP so verify works.
            if ($this->allowDebugOtpFallback()) {
                Cache::put($this->otpCacheKey($phone), [
                    'otp_hash' => Hash::make($otp),
                    'attempts' => 0,
                ], self::OTP_TTL_SECONDS);
                Cache::put($cooldownKey, true, self::COOLDOWN_SECONDS);

                $response = [
                    'ok' => true,
                    'status' => 200,
                    'message' => 'کۆدی پشتڕاستکردنەوە بۆ واتسئاپ نێردرا (دێبەگ)',
                    'expires_in' => self::OTP_TTL_SECONDS,
                    'debug_otp' => $otp,
                ];

                return $response;
            }

            return [
                'ok' => false,
                'status' => 502,
                'message' => $e->getMessage() !== ''
                    ? $e->getMessage()
                    : 'ناردنی کۆد سەرکەوتوو نەبوو',
            ];
        }

        $response = [
            'ok' => true,
            'status' => 200,
            'message' => 'کۆدی پشتڕاستکردنەوە بۆ واتسئاپ نێردرا',
            'expires_in' => self::OTP_TTL_SECONDS,
        ];

        if ($this->allowDebugOtpFallback()) {
            $response['debug_otp'] = $otp;
        }

        return $response;
    }

    /**
     * Verify OTP and issue a Sanctum token for the customer (find or create).
     *
     * @return array{ok: bool, status: int, message: string, token?: string, user?: User}
     */
    public function verifyOtp(string $rawPhone, string $code, ?string $name = null, ?string $deviceName = null, ?string $fcmToken = null): array
    {
        $phone = $this->normalizeLocalPhone($rawPhone);
        if ($phone === null) {
            return [
                'ok' => false,
                'status' => 422,
                'message' => 'ژمارەی مۆبایل نادروستە — فۆرماتی عێراقی: 0750 000 0000',
            ];
        }

        $otpDigits = preg_replace('/\D+/', '', $code) ?? '';
        if (strlen($otpDigits) !== 6) {
            return [
                'ok' => false,
                'status' => 422,
                'message' => 'کۆدی پشتڕاستکردنەوە دەبێت ٦ ژمارە بێت.',
            ];
        }

        $cacheKey = $this->otpCacheKey($phone);
        /** @var array<string, mixed>|null $stored */
        $stored = Cache::get($cacheKey);
        if (! is_array($stored) || empty($stored['otp_hash'])) {
            return [
                'ok' => false,
                'status' => 400,
                'message' => 'هیچ کۆدێک بۆ ئەم ژمارەیە نەنێردراوە',
            ];
        }

        $attempts = (int) ($stored['attempts'] ?? 0);
        if ($attempts >= self::MAX_VERIFY_ATTEMPTS) {
            Cache::forget($cacheKey);

            return [
                'ok' => false,
                'status' => 429,
                'message' => 'هەوڵەکان زۆر بوون، دووبارە کۆد داوا بکە',
            ];
        }

        if (! Hash::check($otpDigits, (string) $stored['otp_hash'])) {
            $stored['attempts'] = $attempts + 1;
            Cache::put($cacheKey, $stored, self::OTP_TTL_SECONDS);

            return [
                'ok' => false,
                'status' => 400,
                'message' => 'کۆدی پشتڕاستکردنەوە هەڵەیە',
            ];
        }

        Cache::forget($cacheKey);

        $user = User::query()->where('phone', $phone)->first();
        if ($user) {
            if (! $user->is_active) {
                return [
                    'ok' => false,
                    'status' => 403,
                    'message' => 'هەژمارەکەت لەلایەن بەڕێوەبەرەوە بلۆک کراوە. تکایە پەیوەندی بە پشتگیری بکە.',
                ];
            }
            if (! $user->isCustomer()) {
                return [
                    'ok' => false,
                    'status' => 403,
                    'message' => 'چوونەژوورەوە بە واتسئاپ تەنها بۆ هەژماری کڕیارە.',
                ];
            }
        } else {
            $displayName = trim((string) $name);
            if ($displayName === '') {
                $displayName = $phone;
            }

            $user = User::create([
                'name' => $displayName,
                'phone' => $phone,
                'password' => SecurePassword::generate(16),
                'role' => 'customer',
                'language' => 'ku',
                'is_active' => true,
            ]);
        }

        $loginUpdate = ['last_login_at' => now()];
        if (is_string($fcmToken) && $fcmToken !== '') {
            $loginUpdate['fcm_token'] = $fcmToken;
        }
        $user->update($loginUpdate);

        $token = $user->createToken($deviceName ?: 'rega-customer-whatsapp')->plainTextToken;

        return [
            'ok' => true,
            'status' => 200,
            'message' => 'بە سەرکەوتوویی چوویتە ژوورەوە',
            'token' => $token,
            'user' => $user,
        ];
    }

    private function normalizeLocalPhone(string $raw): ?string
    {
        $digits = preg_replace('/\D+/', '', trim($raw)) ?? '';

        if (preg_match('/^07\d{9}$/', $digits)) {
            return $digits;
        }

        // Accept WhatsApp-style 9647xxxxxxxxx from paste / Copy code flows.
        if (preg_match('/^9647\d{9}$/', $digits)) {
            return '0' . substr($digits, 3);
        }

        return null;
    }

    private function otpCacheKey(string $phone): string
    {
        return 'rega_wa_login_otp:' . $phone;
    }

    private function cooldownCacheKey(string $phone): string
    {
        return 'rega_wa_login_cd:' . $phone;
    }

    private function allowDebugOtpFallback(): bool
    {
        return ! app()->environment('production') && app()->hasDebugModeEnabled();
    }
}
