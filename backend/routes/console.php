<?php

use App\Services\Secretary\WorkSessionService;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Schedule::call(fn () => app(WorkSessionService::class)->closeAutomaticallyExpired())
    ->everyMinute()
    ->name('work-sessions-auto-close');
