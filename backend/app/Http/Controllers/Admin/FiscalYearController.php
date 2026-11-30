<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\StoreFiscalYearRequest;
use App\Models\FiscalYear;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class FiscalYearController extends Controller
{
    public function index(): JsonResponse
    {
        $years = FiscalYear::withCount([
            'orders',
            'payments',
            'expenses',
            'cashFlows',
            'dailyRegisters',
        ])
            ->orderByDesc('start_date')
            ->get();

        return response()->json([
            'success' => true,
            'fiscal_years' => $years,
        ]);
    }

    public function store(StoreFiscalYearRequest $request): JsonResponse
    {
        $data = $request->validated();
        $this->ensureNoOverlap($data['start_date'], $data['end_date']);
        $data['created_by'] = $request->user()->id;

        if (! empty($data['is_active'])) {
            FiscalYear::where('is_active', true)->update(['is_active' => false]);
        }

        $year = FiscalYear::create($data);

        return response()->json([
            'success' => true,
            'message' => "L'exercice {$year->name} a été créé avec succès.",
            'fiscal_year' => $year,
        ], 201);
    }

    public function update(Request $request, FiscalYear $fiscalYear): JsonResponse
    {
        abort_if($fiscalYear->status === 'closed', 409, 'Un exercice clôturé ne peut pas être modifié.');

        $data = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'code' => ['required', 'string', 'max:50', 'unique:fiscal_years,code,'.$fiscalYear->id],
            'start_date' => ['required', 'date'],
            'end_date' => ['required', 'date', 'after_or_equal:start_date'],
            'notes' => ['nullable', 'string'],
        ]);
        $hasActivity = $this->hasActivity($fiscalYear);
        $datesOrCodeChanged = $data['code'] !== $fiscalYear->code
            || $data['start_date'] !== $fiscalYear->start_date->toDateString()
            || $data['end_date'] !== $fiscalYear->end_date->toDateString();

        if ($hasActivity && $datesOrCodeChanged) {
            throw ValidationException::withMessages([
                'fiscal_year' => 'Le code et les dates ne peuvent pas changer après l’enregistrement d’opérations. Vous pouvez toujours modifier le nom.',
            ]);
        }

        $this->ensureNoOverlap($data['start_date'], $data['end_date'], $fiscalYear->id);
        $fiscalYear->update($data);

        return response()->json([
            'success' => true,
            'message' => 'Exercice fiscal mis à jour.',
            'fiscal_year' => $fiscalYear->fresh()->loadCount([
                'orders',
                'payments',
                'expenses',
                'cashFlows',
                'dailyRegisters',
            ]),
        ]);
    }

    public function destroy(FiscalYear $fiscalYear): JsonResponse
    {
        abort_if($fiscalYear->is_active, 409, 'Désactivez l’exercice avant de le supprimer.');
        abort_if($this->hasActivity($fiscalYear), 409, 'Un exercice contenant des opérations ne peut pas être supprimé.');

        $fiscalYear->delete();

        return response()->json([
            'success' => true,
            'message' => 'Exercice fiscal supprimé.',
        ]);
    }

    public function activate(FiscalYear $fiscalYear): JsonResponse
    {
        if ($fiscalYear->status === 'closed') {
            return response()->json([
                'success' => false,
                'message' => "Impossible d'activer un exercice clôturé.",
            ], 422);
        }

        FiscalYear::where('id', '!=', $fiscalYear->id)->update(['is_active' => false]);
        $fiscalYear->update(['is_active' => true]);

        return response()->json([
            'success' => true,
            'message' => "L'exercice {$fiscalYear->name} ({$fiscalYear->code}) est désormais l'exercice actif.",
            'fiscal_year' => $fiscalYear,
        ]);
    }

    public function close(FiscalYear $fiscalYear): JsonResponse
    {
        $fiscalYear->update([
            'status' => 'closed',
            'is_active' => false,
        ]);

        return response()->json([
            'success' => true,
            'message' => "L'exercice {$fiscalYear->name} a été clôturé avec succès.",
            'fiscal_year' => $fiscalYear,
        ]);
    }

    private function ensureNoOverlap(string $startDate, string $endDate, ?int $exceptId = null): void
    {
        $overlap = FiscalYear::query()
            ->where('id', '!=', $exceptId ?? 0)
            ->whereDate('start_date', '<=', $endDate)
            ->whereDate('end_date', '>=', $startDate)
            ->exists();

        if ($overlap) {
            throw ValidationException::withMessages([
                'start_date' => 'Les dates se chevauchent avec un autre exercice fiscal.',
            ]);
        }
    }

    private function hasActivity(FiscalYear $fiscalYear): bool
    {
        return $fiscalYear->orders()->exists()
            || $fiscalYear->payments()->exists()
            || $fiscalYear->expenses()->exists()
            || $fiscalYear->cashFlows()->exists()
            || $fiscalYear->dailyRegisters()->exists();
    }
}
