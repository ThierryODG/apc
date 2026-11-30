<?php

namespace App\Http\Middleware;

use App\Models\User;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class EnsureUserRole
{
    /**
     * Handle an incoming request.
     *
     * @param  Closure(Request): (Response)  $next
     */
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (! $user) {
            return response()->json([
                'success' => false,
                'message' => 'Non authentifié. Veuillez vous connecter.',
            ], 401);
        }

        if (! in_array($user->role, $roles, true) && ! $this->allowsCustomRole($request, $roles, $user)) {
            return response()->json([
                'success' => false,
                'message' => 'Accès refusé. Ce module est réservé au profil : '.implode(', ', $roles),
                'user_role' => $user->role,
            ], 403);
        }

        return $next($request);
    }

    private function allowsCustomRole(Request $request, array $roles, User $user): bool
    {
        if (! in_array('admin', $roles, true) || ! $user->customRole) {
            return false;
        }

        $segments = $request->segments();
        if (($segments[0] ?? null) === 'api') {
            array_shift($segments);
        }
        $module = null;

        if (($segments[0] ?? null) === 'admin') {
            $module = match ($segments[1] ?? '') {
                'dashboard' => 'dashboard',
                'company', 'payment-methods' => 'company',
                'fiscal-years' => 'fiscal_years',
                'stock' => 'stock',
                'catalog' => 'catalog',
                default => null,
            };
        } elseif (($segments[0] ?? null) === 'secretary') {
            $module = match ($segments[1] ?? '') {
                'dashboard' => 'dashboard',
                'orders', 'inquiries' => 'sales',
                'customers' => 'customers',
                'products' => 'catalog',
                default => null,
            };
        } elseif (($segments[0] ?? null) === 'accounting') {
            $module = 'accounting';
        } elseif (($segments[0] ?? null) === 'production') {
            $module = 'production';
        }

        if ($module === null || in_array($segments[1] ?? '', ['users', 'roles', 'session'], true)) {
            return false;
        }

        $action = $request->isMethod('get') ? 'view' : 'manage';
        if (in_array('permanent', $segments, true) && $module === 'customers') {
            return false;
        }

        return $user->hasPermission($module, $action);
    }
}
