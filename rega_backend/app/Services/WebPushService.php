<?php

namespace App\Services;

use App\Models\User;
use App\Models\WebPushSubscription;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Self-hosted RFC 8291 (aes128gcm) + RFC 8292 (VAPID ES256) Web Push engine.
 * Works on Android Chrome/Edge/Samsung/Firefox, iOS 16.4+ Home-Screen PWAs,
 * and Desktop browsers when the app/browser is completely closed — with zero
 * external Firebase credentials required.
 */
class WebPushService
{
    private const P256_SPKI_PREFIX_HEX = '3059301306072a8648ce3d020106082a8648ce3d030107034200';

    /** @var array{public_key: string, private_pem: string, subject: string}|null */
    private ?array $vapid = null;

    public function publicKey(): string
    {
        return $this->loadOrCreateVapid()['public_key'];
    }

    /**
     * Send push notification to all Web Push subscriptions belonging to $userIds.
     *
     * @param  iterable<int|string>  $userIds
     * @param  array<string, mixed>  $data
     */
    public function sendToUserIds(iterable $userIds, string $title, string $body, array $data = []): int
    {
        $ids = collect($userIds)
            ->map(fn ($id) => (int) $id)
            ->filter(fn ($id) => $id > 0)
            ->unique()
            ->values();

        if ($ids->isEmpty()) {
            return 0;
        }

        $subs = WebPushSubscription::query()
            ->whereIn('user_id', $ids)
            ->get();

        if ($subs->isEmpty()) {
            return 0;
        }

        $sent = 0;
        foreach ($subs as $sub) {
            try {
                if ($this->sendToSubscription($sub, $title, $body, $data)) {
                    $sent++;
                }
            } catch (Throwable $e) {
                Log::warning('WebPush send exception', [
                    'sub_id' => $sub->id,
                    'user_id' => $sub->user_id,
                    'error' => $e->getMessage(),
                ]);
            }
        }

        return $sent;
    }

    /**
     * Notify all active admin / super_admin / dispatcher accounts (Web Push + FCM).
     *
     * @param  array<string, mixed>  $data
     */
    public function notifyAdmins(string $title, string $body, array $data = []): int
    {
        $adminIds = User::query()
            ->whereIn('role', ['super_admin', 'admin', 'dispatcher'])
            ->where('is_active', true)
            ->pluck('id')
            ->all();

        if (empty($adminIds)) {
            return 0;
        }

        return app(FcmPushService::class)->sendToUserIds($adminIds, $title, $body, $data);
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function sendToSubscription(
        WebPushSubscription $sub,
        string $title,
        string $body,
        array $data = [],
    ): bool {
        $url = (string) ($data['route'] ?? $data['url'] ?? '/');
        $tag = (string) ($data['tag'] ?? $data['type'] ?? 'rega-alert');

        $payloadJson = json_encode([
            'title' => $title,
            'body' => $body,
            'tag' => $tag !== '' ? $tag : 'rega-alert',
            'url' => $url !== '' ? $url : '/',
            'icon' => '/icons/Icon-192.png',
            'badge' => '/icons/Icon-192.png',
            'timestamp' => time() * 1000,
            'data' => $data,
        ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);

        if ($payloadJson === false) {
            return false;
        }

        $encrypted = $this->encryptPayload($payloadJson, $sub->public_key, $sub->auth_token);
        if ($encrypted === null) {
            return false;
        }

        $vapid = $this->loadOrCreateVapid();
        $jwt = $this->createVapidJwt($sub->endpoint, $vapid['subject'], $vapid['private_pem']);
        if ($jwt === null) {
            return false;
        }

        $response = Http::withHeaders([
            'Authorization' => "vapid t={$jwt}, k={$vapid['public_key']}",
            'Content-Encoding' => 'aes128gcm',
            'Content-Type' => 'application/octet-stream',
            'TTL' => '86400',
            'Urgency' => 'high',
        ])
            ->timeout(12)
            ->withBody($encrypted, 'application/octet-stream')
            ->post($sub->endpoint);

        if ($response->successful()) {
            $sub->forceFill(['last_used_at' => now()])->saveQuietly();

            return true;
        }

        $status = $response->status();
        if (in_array($status, [404, 410], true)) {
            $sub->delete();

            return false;
        }

        Log::warning('WebPush HTTP error', [
            'sub_id' => $sub->id,
            'status' => $status,
            'body' => substr($response->body(), 0, 400),
        ]);

        return false;
    }

    /**
     * Encrypt UTF-8 payload using RFC 8291 (aes128gcm) + RFC 8188.
     */
    public function encryptPayload(string $plaintext, string $userPublicKeyB64, string $userAuthB64): ?string
    {
        $uaPublicRaw = $this->base64UrlDecode($userPublicKeyB64);
        $authSecret = $this->base64UrlDecode($userAuthB64);

        if (strlen($uaPublicRaw) !== 65 || $uaPublicRaw[0] !== "\x04" || strlen($authSecret) < 16) {
            Log::warning('WebPush invalid subscriber key lengths', [
                'pub_len' => strlen($uaPublicRaw),
                'auth_len' => strlen($authSecret),
            ]);

            return null;
        }

        $uaSpkiDer = hex2bin(self::P256_SPKI_PREFIX_HEX) . $uaPublicRaw;
        $uaPem = "-----BEGIN PUBLIC KEY-----\n"
            . chunk_split(base64_encode($uaSpkiDer), 64, "\n")
            . "-----END PUBLIC KEY-----\n";
        $uaPubKey = openssl_pkey_get_public($uaPem);
        if ($uaPubKey === false) {
            return null;
        }

        $asPrivKey = openssl_pkey_new([
            'curve_name' => 'prime256v1',
            'private_key_type' => OPENSSL_KEYTYPE_EC,
        ]);
        if ($asPrivKey === false) {
            return null;
        }

        $asDetails = openssl_pkey_get_details($asPrivKey);
        if (! is_array($asDetails) || ! isset($asDetails['ec']['x'], $asDetails['ec']['y'])) {
            return null;
        }

        $asPublicRaw = "\x04"
            . str_pad($asDetails['ec']['x'], 32, "\x00", STR_PAD_LEFT)
            . str_pad($asDetails['ec']['y'], 32, "\x00", STR_PAD_LEFT);

        $ecdhSecret = openssl_pkey_derive($uaPubKey, $asPrivKey, 32);
        if ($ecdhSecret === false || strlen($ecdhSecret) === 0) {
            return null;
        }
        $ecdhSecret = str_pad($ecdhSecret, 32, "\x00", STR_PAD_LEFT);

        $keyInfo = "WebPush: info\x00" . $uaPublicRaw . $asPublicRaw;
        $ikm = hash_hkdf('sha256', $ecdhSecret, 32, $keyInfo, $authSecret);

        $salt = random_bytes(16);
        $cek = hash_hkdf('sha256', $ikm, 16, "Content-Encoding: aes128gcm\x00", $salt);
        $nonce = hash_hkdf('sha256', $ikm, 12, "Content-Encoding: nonce\x00", $salt);

        $record = $plaintext . "\x02";
        $tag = '';
        $ciphertext = openssl_encrypt(
            $record,
            'aes-128-gcm',
            $cek,
            OPENSSL_RAW_DATA,
            $nonce,
            $tag,
            '',
            16,
        );

        if ($ciphertext === false || strlen($tag) !== 16) {
            return null;
        }

        $header = $salt . pack('N', 4096) . chr(65) . $asPublicRaw;

        return $header . $ciphertext . $tag;
    }

    /**
     * @return array{public_key: string, private_pem: string, subject: string}
     */
    private function loadOrCreateVapid(): array
    {
        if ($this->vapid !== null) {
            return $this->vapid;
        }

        $path = storage_path('app/vapid.json');
        if (is_readable($path)) {
            $decoded = json_decode((string) file_get_contents($path), true);
            if (is_array($decoded)
                && ! empty($decoded['public_key'])
                && ! empty($decoded['private_pem'])) {
                return $this->vapid = [
                    'public_key' => (string) $decoded['public_key'],
                    'private_pem' => (string) $decoded['private_pem'],
                    'subject' => (string) ($decoded['subject'] ?? 'mailto:support@rega.iq'),
                ];
            }
        }

        $pkey = openssl_pkey_new([
            'curve_name' => 'prime256v1',
            'private_key_type' => OPENSSL_KEYTYPE_EC,
        ]);
        if ($pkey === false) {
            throw new \RuntimeException('Failed to generate VAPID EC keypair');
        }

        $privatePem = '';
        openssl_pkey_export($pkey, $privatePem);
        $details = openssl_pkey_get_details($pkey);
        $rawPub = "\x04"
            . str_pad($details['ec']['x'], 32, "\x00", STR_PAD_LEFT)
            . str_pad($details['ec']['y'], 32, "\x00", STR_PAD_LEFT);

        $vapid = [
            'public_key' => $this->base64UrlEncode($rawPub),
            'private_pem' => $privatePem,
            'subject' => (string) env('VAPID_SUBJECT', 'mailto:support@rega.iq'),
        ];

        @mkdir(dirname($path), 0775, true);
        @file_put_contents($path, json_encode($vapid, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES));

        return $this->vapid = $vapid;
    }

    private function createVapidJwt(string $endpoint, string $subject, string $privatePem): ?string
    {
        $parts = parse_url($endpoint);
        if (! is_array($parts) || empty($parts['scheme']) || empty($parts['host'])) {
            return null;
        }

        $aud = $parts['scheme'] . '://' . $parts['host']
            . (isset($parts['port']) ? ':' . $parts['port'] : '');

        $header = $this->base64UrlEncode((string) json_encode(['typ' => 'JWT', 'alg' => 'ES256']));
        $claims = $this->base64UrlEncode((string) json_encode([
            'aud' => $aud,
            'exp' => time() + 43200,
            'sub' => $subject,
        ], JSON_UNESCAPED_SLASHES));

        $signingInput = $header . '.' . $claims;
        $derSig = '';
        if (! openssl_sign($signingInput, $derSig, $privatePem, OPENSSL_ALGO_SHA256)) {
            return null;
        }

        $rawSig = $this->ecdsaDerToRaw($derSig);
        if ($rawSig === null) {
            return null;
        }

        return $signingInput . '.' . $this->base64UrlEncode($rawSig);
    }

    /**
     * Convert ASN.1 DER ECDSA signature to fixed 64-byte raw R||S for JWT ES256.
     */
    private function ecdsaDerToRaw(string $der): ?string
    {
        $len = strlen($der);
        if ($len < 8 || ord($der[0]) !== 0x30) {
            return null;
        }

        $offset = 2;
        if ((ord($der[1]) & 0x80) !== 0) {
            $offset = 2 + (ord($der[1]) & 0x7f);
        }

        if ($offset >= $len || ord($der[$offset]) !== 0x02) {
            return null;
        }
        $rLen = ord($der[$offset + 1]);
        $r = substr($der, $offset + 2, $rLen);
        $offset += 2 + $rLen;

        if ($offset >= $len || ord($der[$offset]) !== 0x02) {
            return null;
        }
        $sLen = ord($der[$offset + 1]);
        $s = substr($der, $offset + 2, $sLen);

        $r = ltrim($r, "\x00");
        $s = ltrim($s, "\x00");
        if (strlen($r) > 32 || strlen($s) > 32) {
            return null;
        }

        return str_pad($r, 32, "\x00", STR_PAD_LEFT) . str_pad($s, 32, "\x00", STR_PAD_LEFT);
    }

    private function base64UrlEncode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }

    private function base64UrlDecode(string $data): string
    {
        $b64 = strtr(trim($data), '-_', '+/');
        $pad = strlen($b64) % 4;
        if ($pad > 0) {
            $b64 .= str_repeat('=', 4 - $pad);
        }
        $out = base64_decode($b64, true);

        return $out === false ? '' : $out;
    }
}
