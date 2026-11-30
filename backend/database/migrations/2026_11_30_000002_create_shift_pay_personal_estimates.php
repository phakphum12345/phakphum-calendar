<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('shift_pay_personal_estimates', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignUuid('profile_id')->constrained('employee_compensation_profiles')->restrictOnDelete();
            $table->date('period_start');
            $table->date('period_end');
            $table->string('status', 16)->default('estimate');
            $table->char('currency_code', 3);
            $table->decimal('total_amount', 14, 4);
            $table->unsignedInteger('line_count');
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->json('estimate_snapshot');
            $table->timestamps();

            $table->unique(
                ['user_id', 'idempotency_key'],
                'shift_pay_personal_estimate_idempotency_unique',
            );
            $table->index(
                ['user_id', 'period_start'],
                'shift_pay_personal_estimate_period_index',
            );
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('shift_pay_personal_estimates');
    }
};
