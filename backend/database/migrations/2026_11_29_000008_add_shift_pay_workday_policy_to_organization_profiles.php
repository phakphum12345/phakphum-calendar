<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('organization_shift_pay_profiles', function (Blueprint $table): void {
            $table->json('weekly_days_off')->nullable();
            $table->json('date_overrides')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('organization_shift_pay_profiles', function (Blueprint $table): void {
            $table->dropColumn(['weekly_days_off', 'date_overrides']);
        });
    }
};
