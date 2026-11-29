<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\WebPushSubscription;
use App\Services\WebPushService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WebPushController extends Controller
{
    public function vapidPublicKey(WebPushService $webPush): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => [
                'public_key' => $webPush->publicKey(),
            ],
        ]);
    }

    public function subscribe(Request $request, WebPushService $webPush): JsonResponse
    {
        $validated = $request->validate([
            'endpoint' => ['required', 'string', 'max:2048'],
            'keys' => ['required', 'array'],
            'keys.p256dh' => ['required', 'string', 'max:255'],
            'keys.auth' => ['required', 'string', 'max:120'],
            'app' => ['nullable', 'string', 'in:admin,delivery,vendor,customer'],
            'content_encoding' => ['nullable', 'string', 'max:32'],
        ]);

        $user = $request->user();
        $defaultApp = match ($user->role) {
            'super_admin', 'admin', 'dispatcher' => 'admin',
            'driver' => 'delivery',
            'vendor' => 'vendor',
            default => 'customer',
        };

        $hash = hash('sha256', $validated['endpoint']);

        $sub = WebPushSubscription::query()->updateOrCreate(
            ['endpoint_hash' => $hash],
            [
                'user_id' => $user->id,
                'app' => $validated['app'] ?? $defaultApp,
                'endpoint' => $validated['endpoint'],
                'public_key' => $validated['keys']['p256dh'],
                'auth_token' => $validated['keys']['auth'],
                'content_encoding' => $validated['content_encoding'] ?? 'aes128gcm',
                'user_agent' => substr((string) $request->userAgent(), 0, 255),
                'last_used_at' => now(),
            ],
        );

        return response()->json([
            'success' => true,
            'message' => 'ئاگادارکردنەوەی مۆبایل چالاککرا.',
            'data' => [
                'id' => $sub->id,
                'public_key' => $webPush->publicKey(),
            ],
        ]);
    }

    public function unsubscribe(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'endpoint' => ['required', 'string', 'max:2048'],
        ]);

        $hash = hash('sha256', $validated['endpoint']);
        WebPushSubscription::query()
            ->where('user_id', $request->user()->id)
            ->where('endpoint_hash', $hash)
            ->delete();

        return response()->json([
            'success' => true,
            'message' => 'ئاگادارکردنەوە ڕاگیرا.',
        ]);
    }

    public function status(Request $request, WebPushService $webPush): JsonResponse
    {
        $count = WebPushSubscription::query()
            ->where('user_id', $request->user()->id)
            ->count();

        return response()->json([
            'success' => true,
            'data' => [
                'subscribed' => $count > 0,
                'devices_count' => $count,
                'public_key' => $webPush->publicKey(),
            ],
        ]);
    }

    public function sendTest(Request $request, WebPushService $webPush): JsonResponse
    {
        $user = $request->user();
        $sent = $webPush->sendToUserIds(
            [$user->id],
            'تاقیکردنەوەی ئاگاداری REGA 🔔',
            'ئاگادارکردنەوەی مۆبایل بە سەرکەوتوویی کاردەکات تەنانەت کاتێک ئەپەکە داخراوە!',
            [
                'type' => 'test',
                'tag' => 'rega-test-' . time(),
                'route' => '/',
            ],
        );

        return response()->json([
            'success' => $sent > 0,
            'message' => $sent > 0
                ? 'ئاگاداری تاقیکردنەوە نێردرا بۆ ئامێرەکەت.'
                : 'هیچ ئامێرێکی چالاک نەدۆزرایەوە — سەرەتا ئاگادارکردنەوە چالاک بکە.',
            'data' => [
                'sent' => $sent,
            ],
        ], $sent > 0 ? 200 : 422);
    }
}
