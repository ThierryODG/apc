<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Role;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class RoleController extends Controller
{
    public function index(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'modules' => Role::modules(),
            'roles' => Role::query()->withCount('users')->orderBy('is_system', 'desc')
                ->orderBy('name')->get(),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:80'],
            'permissions' => ['required', 'array'],
            'permissions.*' => ['array'],
            'permissions.*.view' => ['sometimes', 'boolean'],
            'permissions.*.manage' => ['sometimes', 'boolean'],
        ]);
        $permissions = $this->validatedPermissions($data['permissions']);
        $slug = Str::slug($data['name']) ?: 'role';
        $baseSlug = $slug;
        $suffix = 2;
        while (Role::where('slug', $slug)->exists()) {
            $slug = Str::limit($baseSlug, 25, '').'-'.$suffix++;
        }

        $role = Role::create([
            'slug' => $slug,
            'name' => $data['name'],
            'permissions' => $permissions,
            'is_system' => false,
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Le rôle a été créé.',
            'role' => $role->loadCount('users'),
        ], 201);
    }

    public function update(Request $request, Role $role): JsonResponse
    {
        abort_if($role->is_system, 403, 'Les rôles système ne peuvent pas être modifiés.');

        $data = $request->validate([
            'name' => ['required', 'string', 'max:80'],
            'permissions' => ['required', 'array'],
            'permissions.*' => ['array'],
            'permissions.*.view' => ['sometimes', 'boolean'],
            'permissions.*.manage' => ['sometimes', 'boolean'],
        ]);

        $role->update([
            'name' => $data['name'],
            'permissions' => $this->validatedPermissions($data['permissions']),
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Le rôle a été mis à jour.',
            'role' => $role->fresh()->loadCount('users'),
        ]);
    }

    public function destroy(Role $role): JsonResponse
    {
        abort_if($role->is_system, 403, 'Les rôles système ne peuvent pas être supprimés.');
        abort_if($role->users()->exists(), 409, 'Ce rôle est attribué à des utilisateurs.');

        $role->delete();

        return response()->json([
            'success' => true,
            'message' => 'Le rôle a été supprimé.',
        ]);
    }

    private function validatedPermissions(array $permissions): array
    {
        $modules = Role::modules();
        $validated = [];

        foreach ($permissions as $module => $actions) {
            if (! array_key_exists($module, $modules) || ! is_array($actions)) {
                throw ValidationException::withMessages([
                    'permissions' => ['Un module ou une permission est invalide.'],
                ]);
            }

            $view = filter_var($actions['view'] ?? false, FILTER_VALIDATE_BOOLEAN);
            $manage = filter_var($actions['manage'] ?? false, FILTER_VALIDATE_BOOLEAN);
            $validated[$module] = [
                'view' => $view || $manage,
                'manage' => $manage,
            ];
        }

        return $validated;
    }
}
