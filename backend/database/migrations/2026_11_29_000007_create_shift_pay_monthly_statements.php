<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('shift_pay_monthly_statements', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('organization_id')->constrained('organizations')->restrictOnDelete();
            $table->string('employee_id', 128);
            $table->date('period_start');
            $table->date('period_end');
            $table->unsignedInteger('version')->default(1);
            $table->foreignUuid('supersedes_statement_id')->nullable()
                ->constrained('shift_pay_monthly_statements')->restrictOnDelete();
            $table->text('correction_reason')->nullable();
            $table->string('status', 16)->default('issued');
            $table->foreignId('issued_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->char('currency_code', 3);
            $table->decimal('total_amount', 14, 4);
            $table->unsignedInteger('line_count');
            $table->json('statement_snapshot');
            $table->timestamp('issued_at');
            $table->timestamps();
            $table->unique(
                ['organization_id', 'employee_id', 'period_start', 'version'],
                'shift_pay_statement_period_version_unique',
            );
            $table->unique(
                ['organization_id', 'issued_by_user_id', 'idempotency_key'],
                'shift_pay_statement_idempotency_unique',
            );
            $table->index(
                ['organization_id', 'employee_id', 'period_start', 'status'],
                'shift_pay_statement_employee_period_index',
            );
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('shift_pay_monthly_statements');
    }
};
