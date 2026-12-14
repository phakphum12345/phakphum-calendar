<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('configuration_documents', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->string('scope_type', 24);
            $table->string('scope_id', 128);
            $table->foreignId('owner_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignUuid('organization_id')->nullable()->constrained('organizations')->restrictOnDelete();
            $table->string('config_key', 160);
            $table->unsignedSmallInteger('schema_version')->default(1);
            $table->unsignedInteger('version')->default(1);
            $table->json('payload');
            $table->date('effective_from')->nullable();
            $table->date('effective_to')->nullable();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('updated_by_user_id')->constrained('users')->restrictOnDelete();
            $table->timestamps();
            $table->unique(['scope_type', 'scope_id', 'config_key'], 'configuration_documents_scope_key_unique');
            $table->index(['organization_id', 'config_key'], 'configuration_documents_org_key_index');
            $table->index(['owner_user_id', 'config_key'], 'configuration_documents_user_key_index');
        });

        Schema::create('configuration_document_revisions', function (Blueprint $table): void {
            $table->uuid('id')->primary();
            $table->foreignUuid('document_id')->constrained('configuration_documents')->restrictOnDelete();
            $table->unsignedInteger('version');
            $table->unsignedSmallInteger('schema_version');
            $table->json('payload');
            $table->json('previous_payload')->nullable();
            $table->date('effective_from')->nullable();
            $table->date('effective_to')->nullable();
            $table->foreignId('actor_user_id')->constrained('users')->restrictOnDelete();
            $table->timestamp('created_at');
            $table->unique(['document_id', 'version'], 'configuration_document_revision_version_unique');
            $table->index(['actor_user_id', 'created_at'], 'configuration_document_revision_actor_index');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('configuration_document_revisions');
        Schema::dropIfExists('configuration_documents');
    }
};
