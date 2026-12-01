<?php

namespace App\Services;

use App\Models\DriverProfile;
use App\Models\DriverSchedule;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class DriverScheduleService
{
    public const TIMEZONE = 'Asia/Baghdad';

    /** Day labels (weekday 0–6) for admin UI payloads. */
    public const WEEKDAY_LABELS_KU = [
        0 => 'یەکشەممە',
        1 => 'دووشەممە',
        2 => 'سێشەممە',
        3 => 'چوارشەممە',
        4 => 'پێنجشەممە',
        5 => 'هەینی',
        6 => 'شەممە',
    ];

    public function hasSchedule(DriverProfile $profile): bool
    {
        if ($profile->relationLoaded('schedules')) {
            return $profile->schedules->isNotEmpty();
        }

        return DriverSchedule::query()
            ->where('driver_profile_id', $profile->id)
            ->exists();
    }

    /**
     * Empty schedule = unrestricted (backward compatible).
     */
    public function isWithinWorkingHours(DriverProfile $profile, ?Carbon $at = null): bool
    {
        $at = ($at ?? now())->copy()->timezone(self::TIMEZONE);

        $rows = $profile->relationLoaded('schedules')
            ? $profile->schedules
            : DriverSchedule::query()
                ->where('driver_profile_id', $profile->id)
                ->get();

        if ($rows->isEmpty()) {
            return true;
        }

        $weekday = (int) $at->dayOfWeek;
        /** @var DriverSchedule|null $today */
        $today = $rows->firstWhere('weekday', $weekday);
        if ($today === null) {
            // Partial week saved: missing day = day off
            return false;
        }

        if ($today->is_off) {
            return false;
        }

        $minutes = ((int) $at->format('H')) * 60 + (int) $at->format('i');
        $start = $this->timeToMinutes((string) $today->start_time);
        $end = $this->timeToMinutes((string) $today->end_time);

        if ($start === $end) {
            // Same start/end = all day when not off
            return true;
        }

        if ($start < $end) {
            return $minutes >= $start && $minutes < $end;
        }

        // Overnight: e.g. 22:00 → 06:00
        return $minutes >= $start || $minutes < $end;
    }

    /**
     * @return list<array{weekday:int,label_ku:string,start_time:string,end_time:string,is_off:bool}>
     */
    public function serializeWeek(DriverProfile $profile): array
    {
        $rows = $profile->relationLoaded('schedules')
            ? $profile->schedules->keyBy('weekday')
            : DriverSchedule::query()
                ->where('driver_profile_id', $profile->id)
                ->get()
                ->keyBy('weekday');

        $out = [];
        for ($d = 0; $d <= 6; $d++) {
            /** @var DriverSchedule|null $row */
            $row = $rows->get($d);
            $out[] = [
                'weekday' => $d,
                'label_ku' => self::WEEKDAY_LABELS_KU[$d],
                'start_time' => $row ? substr((string) $row->start_time, 0, 5) : '09:00',
                'end_time' => $row ? substr((string) $row->end_time, 0, 5) : '22:00',
                'is_off' => $row ? (bool) $row->is_off : false,
                'configured' => $row !== null,
            ];
        }

        return $out;
    }

    /**
     * Replace the full week. Pass empty days to clear all restrictions.
     *
     * @param  list<array{weekday?:mixed,start_time?:mixed,end_time?:mixed,is_off?:mixed}>  $days
     */
    public function replaceWeek(DriverProfile $profile, array $days): array
    {
        DB::transaction(function () use ($profile, $days) {
            DriverSchedule::query()
                ->where('driver_profile_id', $profile->id)
                ->delete();

            if ($days === []) {
                return;
            }

            $byWeekday = [];
            foreach ($days as $day) {
                if (! is_array($day) || ! array_key_exists('weekday', $day)) {
                    continue;
                }
                $weekday = (int) $day['weekday'];
                if ($weekday < 0 || $weekday > 6) {
                    continue;
                }
                $byWeekday[$weekday] = [
                    'driver_profile_id' => $profile->id,
                    'weekday' => $weekday,
                    'start_time' => $this->normalizeTime($day['start_time'] ?? '09:00'),
                    'end_time' => $this->normalizeTime($day['end_time'] ?? '22:00'),
                    'is_off' => filter_var($day['is_off'] ?? false, FILTER_VALIDATE_BOOLEAN),
                    'created_at' => now(),
                    'updated_at' => now(),
                ];
            }

            if ($byWeekday !== []) {
                DriverSchedule::query()->insert(array_values($byWeekday));
            }
        });

        $profile->unsetRelation('schedules');
        $profile->load('schedules');

        return $this->serializeWeek($profile);
    }

    private function timeToMinutes(string $time): int
    {
        $time = substr(trim($time), 0, 8);
        $parts = explode(':', $time);
        $h = (int) ($parts[0] ?? 0);
        $m = (int) ($parts[1] ?? 0);

        return max(0, min(24 * 60 - 1, $h * 60 + $m));
    }

    private function normalizeTime(mixed $raw): string
    {
        $s = trim((string) $raw);
        if (preg_match('/^(\d{1,2}):(\d{2})(?::\d{2})?$/', $s, $m)) {
            return sprintf('%02d:%02d:00', (int) $m[1] % 24, (int) $m[2] % 60);
        }

        return '09:00:00';
    }
}
