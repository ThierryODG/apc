<?php

namespace App\Http\Controllers;

use App\Models\Company;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class SettingsAccessController extends Controller
{
    public function status(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'configured' => Company::current()->settings_access_password_hash !== null,
        ]);
    }

    public function show(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'configured' => Company::current()->settings_access_password_hash !== null,
        ]);
    }

    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'password' => ['nullable', 'string', 'min:8', 'max:128'],
        ]);
        $password = trim((string) ($validated['password'] ?? ''));
        Company::current()->forceFill([
            'settings_access_password_hash' => $password === ''
                ? null
                : Hash::make($password),
        ])->save();

        return response()->json([
            'success' => true,
            'configured' => $password !== '',
            'message' => $password === ''
                ? 'Le verrouillage des paramètres a été désactivé.'
                : 'Le mot de passe des paramètres a été enregistré.',
        ]);
    }

    public function verify(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'password' => ['required', 'string', 'max:128'],
        ]);
        $hash = Company::current()->settings_access_password_hash;

        if ($hash === null) {
            throw ValidationException::withMessages([
                'password' => [
                    'Le mot de passe des paramètres n’a pas encore été défini par l’administrateur.',
                ],
            ]);
        }

        if (! Hash::check($validated['password'], $hash)) {
            throw ValidationException::withMessages([
                'password' => ['Mot de passe incorrect.'],
            ]);
        }

        return response()->json(['success' => true]);
    }
}
