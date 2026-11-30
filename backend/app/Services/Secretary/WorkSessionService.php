<?php

namespace App\Services\Secretary;

use App\Models\User;
use App\Models\WorkSession;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class WorkSessionService
{
    public function activeFor(User $user): ?WorkSession
    {
        return $user->workSessions()->whereNull('ended_at')->latest('started_at')->first();
    }

    public function start(User $user): WorkSession
    {
        return DB::transaction(function () use ($user) {
            $user = User::query()->lockForUpdate()->findOrFail($user->id);

            if ($session = $this->activeFor($user)) {
                if ($this->closeIfExpired($session)) {
                    $session = null;
                }
            }

            if ($session) {
                throw ValidationException::withMessages([
                    'session' => 'Une session de travail est déjà ouverte.',
                ]);
            }

            $now = now();

            return $user->workSessions()->create([
                'started_at' => $now,
                'last_activity_at' => $now,
            ]);
        });
    }

    public function resume(User $user): WorkSession
    {
        $session = $this->activeFor($user);

        if (! $session) {
            throw ValidationException::withMessages([
                'session' => 'Aucune session ouverte à reprendre.',
            ]);
        }

        if ($this->closeIfExpired($session)) {
            throw ValidationException::withMessages([
                'session' => 'La session a été clôturée automatiquement après 24 heures.',
            ]);
        }

        $session->update(['last_activity_at' => now()]);

        return $session->fresh();
    }

    public function closeManually(WorkSession $session): WorkSession
    {
        if ($session->ended_at) {
            throw ValidationException::withMessages([
                'session' => 'Cette session est déjà clôturée.',
            ]);
        }

        $session->update([
            'ended_at' => now(),
            'closure_type' => 'manual',
        ]);

        return $session->fresh();
    }

    public function closeAutomaticallyExpired(): int
    {
        $closed = 0;
        $now = now();

        WorkSession::query()
            ->whereNull('ended_at')
            ->where('started_at', '<=', $now->copy()->subHours(24))
            ->orderBy('id')
            ->chunkById(100, function ($sessions) use (&$closed) {
                foreach ($sessions as $session) {
                    $session->update([
                        'ended_at' => $session->started_at->copy()->addHours(24),
                        'closure_type' => 'automatic',
                    ]);
                    $closed++;
                }
            });

        return $closed;
    }

    public function closeIfExpired(WorkSession $session): bool
    {
        $expiresAt = $session->started_at->copy()->addHours(24);

        if ($session->ended_at || now()->lt($expiresAt)) {
            return false;
        }

        $session->update([
            'ended_at' => $expiresAt,
            'closure_type' => 'automatic',
        ]);

        return true;
    }

    public function recordActivity(WorkSession $session): WorkSession
    {
        if ($this->closeIfExpired($session)) {
            throw ValidationException::withMessages([
                'session' => 'La session a été clôturée automatiquement après 24 heures.',
            ]);
        }

        $session->update(['last_activity_at' => now()]);

        return $session->fresh();
    }
}
