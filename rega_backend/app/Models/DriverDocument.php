<?php

namespace App\Models;

use App\Support\MediaTicket;
use App\Support\PublicMedia;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DriverDocument extends Model
{
    protected $fillable = [
        'driver_profile_id',
        'doc_type',
        'document_number',
        'file_url',
        'status',
        'rejection_reason',
        'verified_by',
        'verified_at',
    ];

    protected function casts(): array
    {
        return [
            'verified_at' => 'datetime',
        ];
    }

    protected function fileUrl(): Attribute
    {
        return Attribute::make(
            get: function (?string $value) {
                if ($value === null || $value === '') {
                    return $value;
                }
                $relative = PublicMedia::relativePathFromUrl($value);
                if ($relative && (str_starts_with($relative, 'driver-documents/') || str_starts_with($relative, 'backups/'))) {
                    return MediaTicket::url($relative);
                }

                return $value;
            },
        );
    }

    public function driverProfile(): BelongsTo
    {
        return $this->belongsTo(DriverProfile::class);
    }

    public function verifier(): BelongsTo
    {
        return $this->belongsTo(User::class, 'verified_by');
    }
}

