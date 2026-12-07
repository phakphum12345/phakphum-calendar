<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('employee_compensation_profiles', function (Blueprint $table): void {
            $table->string('shift_pay_rule_classification', 16)
                ->default('dailyPaid')
                ->after('compensation_basis');
        });
    }

    public function down(): void
    {
        Schema::table('employee_compensation_profiles', function (Blueprint $table): void {
            $table->dropColumn('shift_pay_rule_classification');
        });
    }
};
