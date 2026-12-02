<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('shift_pay_calculation_corrections', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignUuid('original_snapshot_id')->constrained('shift_pay_calculation_snapshots', 'id', 'shift_pay_corr_original_snapshot_fk')->restrictOnDelete();
            $table->foreignUuid('replacement_snapshot_id')->constrained('shift_pay_calculation_snapshots', 'id', 'shift_pay_corr_replacement_snapshot_fk')->restrictOnDelete();
            $table->string('idempotency_key', 128);
            $table->char('request_hash', 64);
            $table->text('reason');
            $table->timestamp('created_at');
            $table->unique(['user_id', 'idempotency_key'], 'shift_pay_correction_user_idempotency_unique');
            $table->unique('original_snapshot_id', 'shift_pay_correction_original_unique');
            $table->unique('replacement_snapshot_id', 'shift_pay_correction_replacement_unique');
            $table->index(['user_id', 'created_at'], 'shift_pay_correction_user_created_index');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('shift_pay_calculation_corrections');
    }
};
