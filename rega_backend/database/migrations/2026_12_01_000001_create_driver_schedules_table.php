<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('driver_schedules', function (Blueprint $table) {
            $table->id();
            $table->foreignId('driver_profile_id')->constrained('driver_profiles')->cascadeOnDelete();
            $table->unsignedTinyInteger('weekday'); // 0=Sunday … 6=Saturday (Carbon dayOfWeek)
            $table->time('start_time')->default('09:00:00');
            $table->time('end_time')->default('22:00:00');
            $table->boolean('is_off')->default(false);
            $table->timestamps();

            $table->unique(['driver_profile_id', 'weekday']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('driver_schedules');
    }
};
