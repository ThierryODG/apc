<?php

namespace App\Http\Controllers\Secretary;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\WorkSession;
use App\Services\Secretary\WorkSessionService;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WorkSessionController extends Controller
{
    public function __construct(private WorkSessionService $workSessions) {}

    public function status(Request $request): JsonResponse
    {
        $filters = $request->validate([
            'history_page' => ['sometimes', 'integer', 'min:1'],
        ]);
        $current = $this->workSessions->activeFor($request->user());

        if ($current && $this->workSessions->closeIfExpired($current)) {
            $current = null;
        }

        $history = WorkSession::query()
            ->where('user_id', $request->user()->id)
            ->whereNotNull('ended_at')
            ->latest('started_at')
            ->paginate(
                3,
                ['id', 'user_id', 'started_at', 'last_activity_at', 'ended_at', 'closure_type'],
                'history_page',
                $filters['history_page'] ?? 1,
            );
        $history->getCollection()->transform(function (WorkSession $session) {
            $session->setAttribute('ticket_count', $this->ordersForSession($session)
                ->whereNotIn('status', ['cancelled', 'draft'])
                ->count());

            return $session;
        });

        return response()->json([
            'success' => true,
            'service_end_time' => $request->user()->service_end_time,
            'can_close_manually' => $current !== null,
            'current_session' => $current,
            'history' => $history,
        ]);
    }

    public function orders(Request $request, WorkSession $session): JsonResponse
    {
        abort_unless($session->user_id === $request->user()->id, 403);
        if (! $session->ended_at) {
            $active = $this->workSessions->activeFor($request->user());
            if ($active && $this->workSessions->closeIfExpired($active)) {
                $active = null;
            }
            abort_unless(
                $active?->id === $session->id,
                422,
                'Seules la session en cours et les sessions clôturées sont consultables.',
            );
        }

        $filters = $request->validate([
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
            'page' => ['sometimes', 'integer', 'min:1'],
        ]);
        $orders = $this->ordersForSession($session)
            ->where('status', '!=', 'draft')
            ->with(['customer:id,name,phone,code', 'user:id,name', 'items.product', 'payments'])
            ->orderByDesc('order_date')
            ->paginate($filters['per_page'] ?? 100);

        return response()->json([
            'success' => true,
            'session' => $session,
            'orders' => $orders,
        ]);
    }

    public function start(Request $request): JsonResponse
    {
        $session = $this->workSessions->start($request->user());

        return response()->json(['success' => true, 'session' => $session], 201);
    }

    public function resume(Request $request): JsonResponse
    {
        return response()->json([
            'success' => true,
            'session' => $this->workSessions->resume($request->user()),
        ]);
    }

    public function close(Request $request): JsonResponse
    {
        $session = $this->workSessions->activeFor($request->user());

        abort_if(! $session, 404, 'Aucune session ouverte.');

        if ($this->workSessions->closeIfExpired($session)) {
            return response()->json([
                'success' => true,
                'session' => $session->fresh(),
            ]);
        }

        return response()->json([
            'success' => true,
            'session' => $this->workSessions->closeManually($session),
        ]);
    }

    private function ordersForSession(WorkSession $session): Builder
    {
        return Order::query()
            ->where(function (Builder $query) use ($session) {
                $query->where('work_session_id', $session->id)
                    ->orWhere(function (Builder $legacyQuery) use ($session) {
                        $legacyQuery
                            ->whereNull('work_session_id')
                            ->where('user_id', $session->user_id)
                            ->whereBetween('order_date', [
                                $session->started_at,
                                $session->ended_at ?? now(),
                            ]);
                    });
            });
    }
}
