<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('organization_departments', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')
                ->constrained('organizations')
                ->cascadeOnDelete();
            $table->string('code', 40);
            $table->string('name', 120);
            $table->boolean('is_active')->default(true);
            $table->timestamps();
            $table->unique(
                ['organization_id', 'code'],
                'organization_departments_org_code_unique',
            );
            $table->unique(
                ['organization_id', 'id'],
                'organization_departments_org_id_unique',
            );
            $table->index(
                ['organization_id', 'is_active', 'name'],
                'organization_departments_org_active_name_index',
            );
        });

        Schema::table('organization_memberships', function (Blueprint $table): void {
            $table->uuid('department_id')->nullable()->after('employee_id');
            $table->foreign(
                ['organization_id', 'department_id'],
                'organization_memberships_org_department_foreign',
            )->references(['organization_id', 'id'])
                ->on('organization_departments')
                ->restrictOnDelete();
            $table->index(
                ['organization_id', 'department_id'],
                'organization_memberships_org_department_index',
            );
        });

        Schema::create('organization_department_audit_events', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')
                ->constrained('organizations')
                ->cascadeOnDelete();
            $table->uuid('department_id')->nullable();
            $table->foreign(
                ['organization_id', 'department_id'],
                'organization_department_audit_org_department_foreign',
            )->references(['organization_id', 'id'])
                ->on('organization_departments')
                ->restrictOnDelete();
            $table->foreignId('actor_user_id')
                ->constrained('users')
                ->restrictOnDelete();
            $table->string('action', 32);
            $table->json('before_state')->nullable();
            $table->json('after_state')->nullable();
            $table->timestamp('created_at');
            $table->index(
                ['organization_id', 'created_at'],
                'organization_department_audit_org_created_index',
            );
            $table->index(
                ['department_id', 'created_at'],
                'organization_department_audit_department_created_index',
            );
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('organization_department_audit_events');

        Schema::table('organization_memberships', function (Blueprint $table): void {
            $table->dropForeign('organization_memberships_org_department_foreign');
            $table->dropIndex('organization_memberships_org_department_index');
            $table->dropColumn('department_id');
        });

        Schema::dropIfExists('organization_departments');
    }
};
