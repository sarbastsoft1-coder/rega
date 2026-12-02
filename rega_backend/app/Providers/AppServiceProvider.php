<?php

namespace App\Providers;

use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // Named limiters keep separate counters (anonymous throttle:N,M shares one IP key).
        RateLimiter::for('auth-login', function (Request $request) {
            $identifier = strtolower(trim((string) (
                $request->input('identifier')
                ?: $request->input('phone')
                ?: $request->input('email')
                ?: 'unknown'
            )));

            return [
                Limit::perMinute(5)->by($request->ip().'|'.$identifier),
                Limit::perMinute(20)->by($request->ip()),
            ];
        });

        RateLimiter::for('auth-register', function (Request $request) {
            return Limit::perMinute(5)->by($request->ip());
        });

        RateLimiter::for('auth-otp', function (Request $request) {
            return Limit::perMinute(3)->by($request->ip());
        });

        RateLimiter::for('public-orders', function (Request $request) {
            return Limit::perMinute(20)->by($request->ip());
        });

        RateLimiter::for('public-customer-orders', function (Request $request) {
            return Limit::perMinute(30)->by($request->ip());
        });

        RateLimiter::for('live-telemetry-register', function (Request $request) {
            return Limit::perMinute(30)->by($request->ip());
        });

        RateLimiter::for('live-telemetry-show', function (Request $request) {
            return Limit::perMinute(120)->by($request->ip());
        });
    }
}
