<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_work_confirmations', function (Blueprint $table): void {
            $table->string('task_description', 255)->nullable();
            $table->decimal('task_units', 10, 2)->nullable();
            $table->decimal('accepted_task_units', 10, 2)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('shift_work_confirmations', function (Blueprint $table): void {
            $table->dropColumn(['task_description', 'task_units', 'accepted_task_units']);
        });
    }
};
