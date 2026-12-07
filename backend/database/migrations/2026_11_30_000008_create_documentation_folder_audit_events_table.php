<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('documentation_folder_audit_events', function (Blueprint $table): void {
            $table->bigIncrements('id');
            $table->string('scope', 16);
            $table->string('scope_owner_key', 64);
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->uuid('folder_id');
            $table->string('action', 32);
            $table->string('idempotency_key', 128);
            $table->char('request_sha256', 64);
            $table->string('request_id', 128)->nullable();
            $table->json('metadata')->nullable();
            $table->timestamp('created_at')->useCurrent();
            $table->foreign('folder_id')->references('id')->on('documentation_folders')->restrictOnDelete();
            $table->unique(['scope_owner_key', 'idempotency_key'], 'documentation_folder_audit_idempotency_unique');
            $table->index(['folder_id', 'id'], 'documentation_folder_audit_cursor');
            $table->index(['scope_owner_key', 'id'], 'documentation_folder_audit_scope_cursor');
            $table->index(['actor_user_id', 'id'], 'documentation_folder_audit_actor_cursor');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('documentation_folder_audit_events');
    }
};
