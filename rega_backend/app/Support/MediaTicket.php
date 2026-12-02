<?php

namespace App\Support;

/**
 * Short-lived signature for private files. The admin session token is not put in the URL.
 */
final class MediaTicket
{
    public static function url(string $path, int $ttlSeconds = 600): string
    {
        $path = ltrim(str_replace('\\', '/', $path), '/');
        $exp = time() + $ttlSeconds;
        $sig = self::sign($path, $exp);

        return '/api/v1/media/'.$path.'?exp='.$exp.'&sig='.$sig;
    }

    public static function valid(string $path, ?string $exp, ?string $sig): bool
    {
        if ($exp === null || $sig === null || $sig === '' || ! ctype_digit($exp)) {
            return false;
        }
        if ((int) $exp < time()) {
            return false;
        }

        return hash_equals(self::sign($path, (int) $exp), $sig);
    }

    private static function sign(string $path, int $exp): string
    {
        return hash_hmac('sha256', $path.'|'.$exp, (string) config('app.key'));
    }
}
