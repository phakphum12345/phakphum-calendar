<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('shift_transaction_transfers', function (Blueprint $table): void {
            $table->string('shift_type_id', 128)->nullable()->after('shift_code');
            $table->string('location', 120)->nullable()->after('shift_type_id');
        });
    }

    public function down(): void
    {
        Schema::table('shift_transaction_transfers', function (Blueprint $table): void {
            $table->dropColumn(['shift_type_id', 'location']);
        });
    }
};
