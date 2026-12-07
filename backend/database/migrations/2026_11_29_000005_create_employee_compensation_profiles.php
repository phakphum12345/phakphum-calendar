<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('employee_compensation_profiles', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('owner_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignUuid('organization_id')->nullable()->constrained('organizations')->restrictOnDelete();
            $table->string('employee_id', 128);
            $table->char('scope_key', 64);
            $table->string('employment_relationship', 64);
            $table->string('employment_term', 64);
            $table->string('compensation_basis', 32);
            $table->string('payment_frequency', 32);
            $table->char('currency_code', 3)->default('THB');
            $table->decimal('base_amount', 14, 4);
            $table->date('effective_from');
            $table->date('effective_to')->nullable();
            $table->unsignedInteger('version');
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->timestamps();

            $table->unique(
                ['created_by_user_id', 'idempotency_key'],
                'employee_compensation_creator_idempotency_unique',
            );
            $table->unique(
                ['scope_key', 'employee_id', 'version'],
                'employee_compensation_scope_employee_version_unique',
            );
            $table->index(
                ['owner_user_id', 'employee_id', 'effective_from'],
                'employee_compensation_personal_effective_index',
            );
            $table->index(
                ['organization_id', 'employee_id', 'effective_from'],
                'employee_compensation_org_effective_index',
            );
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('employee_compensation_profiles');
    }
};
