<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Support\MediaTicket;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\PersonalAccessToken;
use Symfony\Component\HttpFoundation\StreamedResponse;

class MediaController extends Controller
{
    /**
     * Stream a public-disk file through the API so CORS middleware applies
     * (needed by Flutter web CanvasKit Image.network cross-origin loads).
     */
    public function show(Request $request, string $path): StreamedResponse
    {
        $path = ltrim(str_replace('\\', '/', $path), '/');
        if ($path === '' || str_contains($path, '..')) {
            abort(404);
        }

        if (str_starts_with($path, 'driver-documents/') || str_starts_with($path, 'backups/')) {
            $ticketOk = MediaTicket::valid($path, $request->query('exp'), $request->query('sig'));
            $user = $ticketOk ? null : $this->actor($request);
            if (! $ticketOk && (! $user || ! in_array($user->role, ['super_admin', 'admin'], true))) {
                abort(403);
            }
        }

        $disk = Storage::disk('public');
        if (! $disk->exists($path)) {
            abort(404);
        }

        $mime = $disk->mimeType($path) ?: 'application/octet-stream';
        $stream = $disk->readStream($path);
        if ($stream === false) {
            abort(404);
        }

        return response()->stream(function () use ($stream): void {
            fpassthru($stream);
            if (is_resource($stream)) {
                fclose($stream);
            }
        }, 200, [
            'Content-Type' => $mime,
            'Cache-Control' => str_starts_with($path, 'driver-documents/') || str_starts_with($path, 'backups/')
                ? 'private, no-store'
                : 'public, max-age=604800',
        ]);
    }

    private function actor(Request $request): ?User
    {
        $fromGuard = $request->user('sanctum');
        if ($fromGuard instanceof User) {
            return $fromGuard;
        }

        $plain = (string) $request->query('access_token', '');
        if ($plain === '') {
            return null;
        }

        $token = PersonalAccessToken::findToken($plain);
        $user = $token?->tokenable;

        return $user instanceof User ? $user : null;
    }
}
