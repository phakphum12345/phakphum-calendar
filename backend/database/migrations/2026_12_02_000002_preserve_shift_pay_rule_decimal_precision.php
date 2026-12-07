<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // MySQL's native JSON number normalization can change the last decimal
        // digits of monetary rule values before PHP applies half-up rounding.
        // These documents are read and written as JSON by the application, so
        // TEXT storage preserves the exact JSON numeric representation.
        Schema::table('user_shift_pay_profiles', function (Blueprint $table): void {
            $table->longText('personal_rules')->nullable()->change();
        });

        Schema::table('organization_shift_pay_profiles', function (Blueprint $table): void {
            $table->longText('rules')->nullable()->change();
        });
    }

    public function down(): void
    {
        Schema::table('organization_shift_pay_profiles', function (Blueprint $table): void {
            $table->json('rules')->nullable()->change();
        });

        Schema::table('user_shift_pay_profiles', function (Blueprint $table): void {
            $table->json('personal_rules')->nullable()->change();
        });
    }
};
