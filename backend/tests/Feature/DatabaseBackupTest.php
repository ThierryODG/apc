<?php

namespace Tests\Feature;

use App\Models\User;
use Database\Seeders\CompanySeeder;
use Database\Seeders\FiscalYearSeeder;
use Database\Seeders\UserSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class DatabaseBackupTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $secretary;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(CompanySeeder::class);
        $this->seed(FiscalYearSeeder::class);
        $this->seed(UserSeeder::class);

        $this->admin = User::where('role', 'admin')->firstOrFail();
        $this->secretary = User::where('role', 'secretary')->firstOrFail();
    }

    public function test_database_backup_and_restore_are_admin_only(): void
    {
        $this->actingAs($this->secretary)
            ->get('/api/admin/database/backup')
            ->assertForbidden();
        $this->actingAs($this->secretary)
            ->post('/api/admin/database/restore/preview')
            ->assertForbidden();
        $this->actingAs($this->secretary)
            ->post('/api/admin/database/restore')
            ->assertForbidden();

        $this->actingAs($this->admin)
            ->get('/api/admin/database/backup')
            ->assertOk()
            ->assertHeader('content-type', 'application/vnd.apc.database-backup');
    }

    public function test_restore_adds_missing_rows_without_overwriting_server_rows(): void
    {
        $missingId = DB::table('customers')->insertGetId([
            'code' => 'BK-CUSTOMER-1',
            'name' => 'Client à restaurer',
            'is_active' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        $existingId = DB::table('customers')->insertGetId([
            'code' => 'BK-CUSTOMER-2',
            'name' => 'Nom de sauvegarde',
            'is_active' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);
        DB::table('customers')->insert([
            'code' => 'BK-CUSTOMER-3',
            'name' => 'Client en conflit dans la sauvegarde',
            'is_active' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $backup = $this->actingAs($this->admin)
            ->get('/api/admin/database/backup')
            ->assertOk()
            ->getContent();

        DB::table('customers')->where('id', $missingId)->delete();
        DB::table('customers')->where('id', $existingId)->update([
            'name' => 'Nom conservé sur le serveur',
        ]);
        DB::table('customers')->where('code', 'BK-CUSTOMER-3')->delete();
        $conflictId = DB::table('customers')->insertGetId([
            'code' => 'BK-CUSTOMER-3',
            'name' => 'Client conservé sur le serveur',
            'is_active' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $preview = $this->actingAs($this->admin)
            ->post('/api/admin/database/restore/preview', [
                'backup' => UploadedFile::fake()->createWithContent(
                    'restore.apcdb',
                    $backup,
                ),
            ])
            ->assertOk()
            ->assertJsonPath('summary.rows_to_add', 1)
            ->assertJsonPath('summary.conflicts', 1);

        $this->actingAs($this->admin)
            ->post('/api/admin/database/restore', [
                'backup' => UploadedFile::fake()->createWithContent(
                    'restore.apcdb',
                    $backup,
                ),
                'preview_token' => $preview->json('preview_token'),
            ])
            ->assertOk()
            ->assertJsonPath('inserted', 1);

        $this->assertDatabaseHas('customers', [
            'id' => $missingId,
            'name' => 'Client à restaurer',
        ]);
        $this->assertDatabaseHas('customers', [
            'id' => $existingId,
            'name' => 'Nom conservé sur le serveur',
        ]);
        $this->assertDatabaseHas('customers', [
            'id' => $conflictId,
            'name' => 'Client conservé sur le serveur',
        ]);
    }
}
