<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\Company;
use App\Models\FiscalYear;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ProfileController extends Controller
{
    public function me(Request $request): JsonResponse
    {
        $user = $request->user();
        $user->loadMissing('customRole');
        $activeYear = FiscalYear::active();
        $company = Company::current();

        return response()->json([
            'success' => true,
            'user' => [
                'id' => $user->id,
                'name' => $user->name,
                'email' => $user->email,
                'role' => $user->role,
                'role_name' => $user->role_name,
                'permissions' => $user->customRole?->permissions ?? [],
                'phone' => $user->phone,
            ],
            'active_fiscal_year' => $activeYear,
            'company' => $company,
        ]);
    }
}
