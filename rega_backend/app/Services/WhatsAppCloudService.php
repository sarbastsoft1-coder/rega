<?php

namespace App\Services;

use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;
use RuntimeException;

/**
 * Meta Cloud API — WhatsApp template messages (customer OTP login).
 * Token must live only in .env (WHATSAPP_PERMANENT_TOKEN).
 */
class WhatsAppCloudService
{
    /**
     * Send the approved login OTP template to an Iraqi mobile number.
     *
     * @return array{to: string, message_id: string|null}
     */
    public function sendLoginOtpTemplate(string $localPhone07, string $otpCode): array
    {
        $token = config('services.whatsapp.permanent_token');
        if (! is_string($token) || $token === '') {
            throw new RuntimeException('WHATSAPP_PERMANENT_TOKEN is missing in environment variables');
        }

        $phoneNumberId = (string) config('services.whatsapp.phone_number_id', '');
        if ($phoneNumberId === '') {
            throw new RuntimeException('WHATSAPP_PHONE_NUMBER_ID is missing in environment variables');
        }

        $to = $this->toWhatsAppRecipient($localPhone07);
        if ($to === null) {
            throw new RuntimeException('Invalid phone number');
        }

        $template = (string) config('services.whatsapp.otp_template', 'rega_login_otp');
        $language = (string) config('services.whatsapp.otp_template_language', 'en');
        $version = (string) config('services.whatsapp.graph_version', 'v22.0');
        $url = "https://graph.facebook.com/{$version}/{$phoneNumberId}/messages";

        $response = Http::timeout(12)
            ->withToken($token)
            ->acceptJson()
            ->asJson()
            ->post($url, [
                'messaging_product' => 'whatsapp',
                'to' => $to,
                'type' => 'template',
                'template' => [
                    'name' => $template,
                    'language' => ['code' => $language],
                    'components' => [
                        [
                            'type' => 'body',
                            'parameters' => [
                                [
                                    'type' => 'text',
                                    'text' => (string) $otpCode,
                                ],
                            ],
                        ],
                    ],
                ],
            ]);

        $data = $response->json();
        if (! is_array($data)) {
            $data = [];
        }

        if (! $response->successful()) {
            $apiMessage = data_get($data, 'error.message');
            Log::warning('rega.whatsapp.otp_failed', [
                'phone' => Str::mask($localPhone07, '*', 3, 5),
                'status' => $response->status(),
                'error' => is_string($apiMessage) ? $apiMessage : Str::limit($response->body(), 400),
            ]);

            throw new RuntimeException(
                is_string($apiMessage) && $apiMessage !== ''
                    ? $apiMessage
                    : 'Failed to send WhatsApp OTP'
            );
        }

        $messageId = data_get($data, 'messages.0.id');
        Log::info('rega.whatsapp.otp_sent', [
            'phone' => Str::mask($localPhone07, '*', 3, 5),
            'to' => Str::mask($to, '*', 3, 6),
            'message_id' => is_string($messageId) ? $messageId : null,
        ]);

        return [
            'to' => $to,
            'message_id' => is_string($messageId) ? $messageId : null,
        ];
    }

    /**
     * Convert local 07xxxxxxxxx to WhatsApp E.164 digits without plus (9647…).
     */
    public function toWhatsAppRecipient(string $localPhone07): ?string
    {
        $digits = preg_replace('/\D+/', '', $localPhone07) ?? '';

        if (preg_match('/^07\d{9}$/', $digits)) {
            return '964' . substr($digits, 1);
        }

        if (preg_match('/^9647\d{9}$/', $digits)) {
            return $digits;
        }

        return null;
    }
}
