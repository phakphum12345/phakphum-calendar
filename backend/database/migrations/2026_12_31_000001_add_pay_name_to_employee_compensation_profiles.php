<?php

use Illuminate\\Database\\Migrations\\Migration;
use Illuminate\\Database\\Schema\\Blueprint;
use Illuminate\\Support\\Facades\\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('employee_compensation_profiles', function (Blueprint $table): void {
            $table->string('pay_name', 128)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('employee_compensation_profiles', function (Blueprint $table): void {
            $table->dropColumn('pay_name');
        });
    }
};
