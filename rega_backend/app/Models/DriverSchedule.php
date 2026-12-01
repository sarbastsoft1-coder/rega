<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DriverSchedule extends Model
{
    protected $fillable = [
        'driver_profile_id',
        'weekday',
        'start_time',
        'end_time',
        'is_off',
    ];

    protected function casts(): array
    {
        return [
            'weekday' => 'integer',
            'is_off' => 'boolean',
        ];
    }

    public function driverProfile(): BelongsTo
    {
        return $this->belongsTo(DriverProfile::class);
    }
}
