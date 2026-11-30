<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('shift_pay_personal_statements', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignUuid('estimate_id')->constrained('shift_pay_personal_estimates')->restrictOnDelete();
            $table->foreignUuid('profile_id')->constrained('employee_compensation_profiles')->restrictOnDelete();
            $table->date('period_start');
            $table->date('period_end');
            $table->unsignedInteger('version')->default(1);
            $table->foreignUuid('supersedes_statement_id')->nullable()
                ->constrained('shift_pay_personal_statements')->restrictOnDelete();
            $table->text('correction_reason')->nullable();
            $table->string('status', 16)->default('issued');
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->char('currency_code', 3);
            $table->decimal('total_amount', 14, 4);
            $table->unsignedInteger('line_count');
            $table->json('statement_snapshot');
            $table->timestamp('issued_at');
            $table->timestamps();

            $table->unique(['user_id', 'estimate_id'], 'shift_pay_personal_statement_estimate_unique');
            $table->unique(['user_id', 'idempotency_key'], 'shift_pay_personal_statement_idempotency_unique');
            $table->unique(['user_id', 'profile_id', 'period_start', 'version'], 'shift_pay_personal_statement_period_version_unique');
            $table->index(['user_id', 'profile_id', 'period_start', 'status'], 'shift_pay_personal_statement_period_index');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('shift_pay_personal_statements');
    }
};
