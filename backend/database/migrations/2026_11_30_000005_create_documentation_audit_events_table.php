<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('documentation_audit_events', function (Blueprint $table): void {
            $table->bigIncrements('id');
            $table->string('scope', 16);
            $table->string('scope_owner_key', 64);
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->uuid('document_id');
            $table->uuid('revision_id')->nullable();
            $table->string('action', 32);
            $table->string('request_id', 128)->nullable();
            $table->json('metadata')->nullable();
            $table->timestamp('created_at')->useCurrent();
            $table->foreign('document_id')->references('id')->on('documentation_documents')->restrictOnDelete();
            $table->index(['document_id', 'id'], 'documentation_audit_document_cursor');
            $table->index(['scope_owner_key', 'id'], 'documentation_audit_scope_cursor');
            $table->index(['actor_user_id', 'id'], 'documentation_audit_actor_cursor');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('documentation_audit_events');
    }
};
