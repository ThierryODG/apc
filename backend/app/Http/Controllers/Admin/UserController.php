<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreUserRequest;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

class UserController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $query = User::select(
            'id',
            'name',
            'email',
            'role',
            'phone',
            'service_end_time',
            'is_active',
            'created_at',
        )->with('customRole:slug,name,permissions,is_system');

        if ($role = $request->input('role')) {
            $query->where('role', $role);
        }

        if ($search = $request->input('search')) {
            $query->where(function ($users) use ($search) {
                $users->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%");
            });
        }

        $users = $query
            ->orderBy('role')
            ->orderBy('name')
            ->paginate(min(100, max(1, $request->integer('per_page', 6))));

        return response()->json([
            'success' => true,
            'users' => $users,
        ]);
    }

    public function store(StoreUserRequest $request): JsonResponse
    {
        $data = $request->validated();
        $data['password'] = Hash::make($data['password']);
        if (isset($data['service_end_time'])) {
            $data['service_end_time'] .= ':00';
        }

        $user = User::create($data);

        return response()->json([
            'success' => true,
            'message' => "L'utilisateur {$user->name} ({$user->role}) a été créé avec succès.",
            'user' => $user->only(['id', 'name', 'email', 'role', 'phone', 'service_end_time', 'is_active']),
        ], 201);
    }

    public function updateServiceEndTime(Request $request, User $user): JsonResponse
    {
        $data = $request->validate([
            'service_end_time' => ['required', 'date_format:H:i'],
        ]);
        $data['service_end_time'] .= ':00';
        $user->update($data);

        return response()->json([
            'success' => true,
            'user' => $user->only(['id', 'name', 'service_end_time']),
        ]);
    }

    public function update(Request $request, User $user): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:150'],
            'email' => ['required', 'string', 'email', 'max:150', 'unique:users,email,'.$user->id],
            'role' => ['required', 'string', 'exists:roles,slug'],
            'phone' => ['nullable', 'string', 'max:50'],
            'password' => ['sometimes', 'nullable', 'string', 'min:6'],
        ]);

        if ($user->is($request->user()) && $data['role'] !== 'admin') {
            abort(403, 'Vous ne pouvez pas modifier votre propre rôle.');
        }

        if (
            $user->role === 'admin'
            && $user->is_active
            && $data['role'] !== 'admin'
            && User::query()->where('role', 'admin')->where('is_active', true)->count() <= 1
        ) {
            abort(409, 'Le dernier administrateur actif ne peut pas être rétrogradé.');
        }

        if (! empty($data['password'])) {
            $data['password'] = Hash::make($data['password']);
        } else {
            unset($data['password']);
        }

        $user->update($data);

        return response()->json([
            'success' => true,
            'message' => "Le compte de {$user->name} a été mis à jour.",
            'user' => $user->fresh()->only([
                'id',
                'name',
                'email',
                'role',
                'phone',
                'service_end_time',
                'is_active',
            ]),
        ]);
    }

    public function toggleActive(Request $request, User $user): JsonResponse
    {
        abort_if($user->is($request->user()), 403, 'Vous ne pouvez pas désactiver votre propre compte.');

        if ($user->role === 'admin' && $user->is_active) {
            abort_if(
                User::query()->where('role', 'admin')->where('is_active', true)->count() <= 1,
                409,
                'Le dernier administrateur actif ne peut pas être désactivé.',
            );
        }

        $user->update(['is_active' => ! $user->is_active]);

        return response()->json([
            'success' => true,
            'message' => "Statut de l'utilisateur {$user->name} mis à jour.",
            'is_active' => $user->is_active,
        ]);
    }
}
