<?php

namespace App\Support;

use Illuminate\Support\Str;

final class SecurePassword
{
    /**
     * Cryptographically random password for auto-provisioned accounts.
     * Never use a shared default like "password123" in application code.
     */
    public static function generate(int $length = 16): string
    {
        return Str::password(max(12, $length));
    }

    /** Normalize Iraqi mobile phones for exact ownership checks. */
    public static function normalizePhone(?string $phone): string
    {
        return preg_replace('/\s+/', '', (string) $phone) ?? '';
    }
}
