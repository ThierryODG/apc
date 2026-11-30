<?php

namespace App\Http\Middleware;

use App\Services\Secretary\WorkSessionService;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureWorkSessionActive
{
    public function __construct(private WorkSessionService $workSessions) {}

    public function handle(Request $request, Closure $next): Response
    {
        $session = $this->workSessions->activeFor($request->user());

        if (! $session) {
            return response()->json([
                'success' => false,
                'message' => 'Ouvrez une session de travail avant d’utiliser le module.',
                'code' => 'WORK_SESSION_REQUIRED',
            ], 409);
        }

        $this->workSessions->recordActivity($session);

        return $next($request);
    }
}
