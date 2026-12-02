<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            if (! Schema::hasColumn('users', 'totp_secret')) {
                $table->text('totp_secret')->nullable();
            }
            if (! Schema::hasColumn('users', 'totp_confirmed_at')) {
                $table->timestamp('totp_confirmed_at')->nullable();
            }
        });
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            if (Schema::hasColumn('users', 'totp_secret')) {
                $table->dropColumn('totp_secret');
            }
            if (Schema::hasColumn('users', 'totp_confirmed_at')) {
                $table->dropColumn('totp_confirmed_at');
            }
        });
    }
};
