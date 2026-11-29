<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_work_confirmations', function (Blueprint $table): void {
            $table->decimal('actual_hours', 5, 2)->nullable()->after('location');
        });
    }

    public function down(): void
    {
        Schema::table('shift_work_confirmations', function (Blueprint $table): void {
            $table->dropColumn('actual_hours');
        });
    }
};
