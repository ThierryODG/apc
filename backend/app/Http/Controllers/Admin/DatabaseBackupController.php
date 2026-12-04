<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Contracts\Encryption\DecryptException;
use Illuminate\Database\QueryException;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Validation\ValidationException;
use JsonException;
use RuntimeException;

class DatabaseBackupController extends Controller
{
    private const FORMAT = 'apc-database-backup';

    private const VERSION = 1;

    public function download()
    {
        $snapshot = DB::transaction(function (): array {
            $tables = Schema::getTableListing();
            sort($tables);

            $schema = [];
            $data = [];
            foreach ($tables as $table) {
                $columns = Schema::getColumnListing($table);
                $indexes = array_map(
                    static fn (array $index): array => [
                        'columns' => $index['columns'] ?? [],
                        'unique' => (bool) ($index['unique'] ?? false),
                        'primary' => (bool) ($index['primary'] ?? false),
                    ],
                    Schema::getIndexes($table),
                );
                usort(
                    $indexes,
                    static fn (array $left, array $right): int => strcmp(
                        json_encode($left) ?: '',
                        json_encode($right) ?: '',
                    ),
                );

                $schema[$table] = [
                    'columns' => $columns,
                    'indexes' => $indexes,
                ];
                $data[$table] = DB::table($table)
                    ->get()
                    ->map(static fn (object $row): array => (array) $row)
                    ->all();
            }

            return [
                'format' => self::FORMAT,
                'version' => self::VERSION,
                'driver' => DB::connection()->getDriverName(),
                'created_at' => now()->toIso8601String(),
                'schema' => $schema,
                'data' => $data,
            ];
        });

        try {
            $json = json_encode($snapshot, JSON_THROW_ON_ERROR);
        } catch (JsonException $exception) {
            throw new RuntimeException(
                'Impossible de sérialiser la sauvegarde de la base.',
                previous: $exception,
            );
        }

        $compressed = gzencode($json, 6);
        if ($compressed === false) {
            throw new RuntimeException(
                'Impossible de compresser la sauvegarde de la base.',
            );
        }

        $encrypted = Crypt::encryptString($compressed);
        $filename = 'apc-database-'.now()->format('Ymd-His').'.apcdb';

        return response($encrypted)
            ->header('Content-Type', 'application/vnd.apc.database-backup')
            ->header(
                'Content-Disposition',
                'attachment; filename="'.$filename.'"',
            )
            ->header('Cache-Control', 'private, no-store');
    }

    public function previewRestore(Request $request)
    {
        $request->validate([
            'backup' => ['required', 'file', 'max:204800'],
        ]);

        $encrypted = $request->file('backup')->get();
        $snapshot = $this->decodeBackup($encrypted);
        $summary = $this->previewMerge($snapshot);
        $previewToken = Crypt::encryptString(json_encode([
            'user_id' => $request->user()->getAuthIdentifier(),
            'backup_hash' => hash('sha256', $encrypted),
            'expires_at' => now()->addMinutes(10)->getTimestamp(),
        ], JSON_THROW_ON_ERROR));

        return response()->json([
            'preview_token' => $previewToken,
            'summary' => $summary,
        ]);
    }

    public function restore(Request $request)
    {
        $request->validate([
            'backup' => ['required', 'file', 'max:204800'],
            'preview_token' => ['required', 'string'],
        ]);

        $encrypted = $request->file('backup')->get();
        $this->validatePreviewToken(
            $request,
            $request->string('preview_token')->toString(),
            $encrypted,
        );
        $snapshot = $this->decodeBackup($encrypted);

        try {
            $summary = DB::transaction(function () use ($snapshot): array {
                $stats = $this->emptySummary();
                foreach ($this->orderedTables(array_keys($snapshot['data'])) as $table) {
                    $indexes = $this->uniqueIndexes($table);
                    $tableStats = [
                        'table' => $table,
                        'inserted' => 0,
                        'skipped' => 0,
                    ];

                    foreach ($snapshot['data'][$table] as $row) {
                        $existing = $this->findExistingRecord(
                            $table,
                            $row,
                            $indexes,
                        );
                        if ($existing !== null) {
                            $tableStats['skipped']++;

                            continue;
                        }

                        DB::table($table)->insert($row);
                        $tableStats['inserted']++;
                    }

                    $stats['inserted'] += $tableStats['inserted'];
                    $stats['skipped'] += $tableStats['skipped'];
                    $stats['tables'][] = $tableStats;
                }

                return $stats;
            });
        } catch (QueryException) {
            throw ValidationException::withMessages([
                'backup' => 'La restauration a été annulée par une contrainte de la base. Aucune modification partielle n’a été conservée.',
            ]);
        }

        return response()->json($summary);
    }

    private function decodeBackup(string $encrypted): array
    {
        try {
            $compressed = Crypt::decryptString($encrypted);
        } catch (DecryptException) {
            throw ValidationException::withMessages([
                'backup' => 'Ce fichier n’est pas une sauvegarde APC valide pour ce serveur.',
            ]);
        }

        $json = gzdecode($compressed);
        if ($json === false) {
            throw ValidationException::withMessages([
                'backup' => 'Le fichier de sauvegarde est corrompu ou incompatible.',
            ]);
        }

        try {
            $snapshot = json_decode($json, true, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            throw ValidationException::withMessages([
                'backup' => 'Le contenu du fichier de sauvegarde est invalide.',
            ]);
        }

        if (
            ! is_array($snapshot)
            || ($snapshot['format'] ?? null) !== self::FORMAT
            || ($snapshot['version'] ?? null) !== self::VERSION
            || ($snapshot['driver'] ?? null) !== DB::connection()->getDriverName()
            || ! is_array($snapshot['schema'] ?? null)
            || ! is_array($snapshot['data'] ?? null)
        ) {
            throw ValidationException::withMessages([
                'backup' => 'Cette sauvegarde est incompatible avec la base de données du serveur.',
            ]);
        }

        foreach ($snapshot['schema'] as $table => $definition) {
            if (
                ! is_string($table)
                || ! is_array($definition)
                || ! is_array($definition['columns'] ?? null)
                || ! is_array($snapshot['data'][$table] ?? null)
                || ! Schema::hasTable($table)
            ) {
                throw ValidationException::withMessages([
                    'backup' => 'La sauvegarde contient une table absente ou invalide.',
                ]);
            }

            $unknownColumns = array_diff(
                $definition['columns'],
                Schema::getColumnListing($table),
            );
            if ($unknownColumns !== []) {
                throw ValidationException::withMessages([
                    'backup' => "La structure de la table {$table} n’est pas compatible avec le serveur.",
                ]);
            }

            foreach ($snapshot['data'][$table] as $row) {
                if (
                    ! is_array($row)
                    || array_diff(array_keys($row), $definition['columns']) !== []
                ) {
                    throw ValidationException::withMessages([
                        'backup' => "Les données de la table {$table} sont invalides.",
                    ]);
                }
            }
        }

        if (array_diff(array_keys($snapshot['data']), array_keys($snapshot['schema'])) !== []) {
            throw ValidationException::withMessages([
                'backup' => 'La sauvegarde contient des données sans schéma correspondant.',
            ]);
        }

        return $snapshot;
    }

    private function previewMerge(array $snapshot): array
    {
        $summary = [
            'rows_to_add' => 0,
            'already_present' => 0,
            'conflicts' => 0,
            'tables' => [],
        ];

        foreach ($snapshot['data'] as $table => $rows) {
            $indexes = $this->uniqueIndexes($table);
            $tableStats = [
                'table' => $table,
                'rows_to_add' => 0,
                'already_present' => 0,
                'conflicts' => 0,
            ];

            foreach ($rows as $row) {
                $existing = $this->findExistingRecord($table, $row, $indexes);
                if ($existing === null) {
                    $tableStats['rows_to_add']++;
                } elseif ($this->hasSamePrimaryKey($indexes, $row, $existing)) {
                    $tableStats['already_present']++;
                } else {
                    $tableStats['conflicts']++;
                }
            }

            foreach (['rows_to_add', 'already_present', 'conflicts'] as $key) {
                $summary[$key] += $tableStats[$key];
            }
            $summary['tables'][] = $tableStats;
        }

        return $summary;
    }

    private function uniqueIndexes(string $table): array
    {
        return array_values(array_filter(
            Schema::getIndexes($table),
            static fn (array $index): bool => (bool) ($index['unique'] ?? false)
                || (bool) ($index['primary'] ?? false),
        ));
    }

    private function findExistingRecord(
        string $table,
        array $row,
        array $indexes,
    ): ?array {
        foreach ($indexes as $index) {
            $columns = $index['columns'] ?? [];
            if ($columns === []) {
                continue;
            }

            $query = DB::table($table);
            $usable = true;
            foreach ($columns as $column) {
                if (! array_key_exists($column, $row) || $row[$column] === null) {
                    $usable = false;
                    break;
                }
                $query->where($column, $row[$column]);
            }

            if (! $usable) {
                continue;
            }

            $existing = $query->first();
            if ($existing !== null) {
                return (array) $existing;
            }
        }

        return null;
    }

    private function hasSamePrimaryKey(
        array $indexes,
        array $row,
        array $existing,
    ): bool {
        foreach ($indexes as $index) {
            if (! (bool) ($index['primary'] ?? false)) {
                continue;
            }

            foreach ($index['columns'] ?? [] as $column) {
                if (
                    ! array_key_exists($column, $row)
                    || ! array_key_exists($column, $existing)
                    || (string) $row[$column] !== (string) $existing[$column]
                ) {
                    return false;
                }
            }

            return true;
        }

        return false;
    }

    private function orderedTables(array $tables): array
    {
        $included = array_fill_keys($tables, true);
        $dependencies = array_fill_keys($tables, []);

        foreach ($tables as $table) {
            foreach (Schema::getForeignKeys($table) as $foreignKey) {
                $parent = $foreignKey['foreign_table'] ?? null;
                if (
                    is_string($parent)
                    && $parent !== $table
                    && isset($included[$parent])
                ) {
                    $dependencies[$table][] = $parent;
                }
            }
        }

        $ordered = [];
        $visited = [];
        $visiting = [];
        $visit = function (string $table) use (
            &$visit,
            &$ordered,
            &$visited,
            &$visiting,
            $dependencies,
        ): void {
            if (isset($visited[$table]) || isset($visiting[$table])) {
                return;
            }
            $visiting[$table] = true;
            foreach ($dependencies[$table] as $parent) {
                $visit($parent);
            }
            unset($visiting[$table]);
            $visited[$table] = true;
            $ordered[] = $table;
        };

        foreach ($tables as $table) {
            $visit($table);
        }

        return $ordered;
    }

    private function validatePreviewToken(
        Request $request,
        string $token,
        string $encryptedBackup,
    ): void {
        try {
            $claims = json_decode(
                Crypt::decryptString($token),
                true,
                512,
                JSON_THROW_ON_ERROR,
            );
        } catch (DecryptException|JsonException) {
            throw ValidationException::withMessages([
                'preview_token' => 'L’aperçu de restauration a expiré. Sélectionnez à nouveau la sauvegarde.',
            ]);
        }

        if (
            ! is_array($claims)
            || (string) ($claims['user_id'] ?? '') !== (string) $request->user()->getAuthIdentifier()
            || ! is_int($claims['expires_at'] ?? null)
            || $claims['expires_at'] < now()->getTimestamp()
            || ! is_string($claims['backup_hash'] ?? null)
            || ! hash_equals(
                $claims['backup_hash'],
                hash('sha256', $encryptedBackup),
            )
        ) {
            throw ValidationException::withMessages([
                'preview_token' => 'L’aperçu ne correspond plus à cette sauvegarde. Sélectionnez-la à nouveau.',
            ]);
        }
    }

    private function emptySummary(): array
    {
        return ['inserted' => 0, 'skipped' => 0, 'tables' => []];
    }
}
