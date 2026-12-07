<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_pay_calculation_snapshots', function (Blueprint $table): void {
            $table->foreignUuid('work_confirmation_id')
                ->nullable()
                ->constrained('shift_work_confirmations')
                ->restrictOnDelete();
            $table->char('assignment_id', 64)->nullable();
            $table->string('schedule_id', 128)->nullable();
            $table->unsignedBigInteger('schedule_generation')->nullable();
            $table->char('schedule_fingerprint', 64)->nullable();
            $table->string('employee_id', 128)->nullable();
            $table->date('roster_date')->nullable();
            $table->index(
                ['work_confirmation_id', 'calculated_at'],
                'shift_pay_snapshot_confirmation_calculated_index',
            );
            $table->index(
                ['organization_id', 'assignment_id'],
                'shift_pay_snapshot_org_assignment_index',
            );
        });
    }

    public function down(): void
    {
        Schema::table('shift_pay_calculation_snapshots', function (Blueprint $table): void {
            $table->dropIndex('shift_pay_snapshot_confirmation_calculated_index');
            $table->dropIndex('shift_pay_snapshot_org_assignment_index');
            $table->dropConstrainedForeignId('work_confirmation_id');
            $table->dropColumn([
                'assignment_id',
                'schedule_id',
                'schedule_generation',
                'schedule_fingerprint',
                'employee_id',
                'roster_date',
            ]);
        });
    }
};
