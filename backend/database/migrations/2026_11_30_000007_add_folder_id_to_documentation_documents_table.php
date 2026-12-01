<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('documentation_documents', function (Blueprint $table): void {
            $table->foreignUuid('folder_id')->nullable()->after('folder_path')
                ->constrained('documentation_folders')->restrictOnDelete();
            $table->index(['scope_owner_key', 'folder_id', 'deleted_at'], 'documentation_document_folder_index');
        });

        DB::table('documentation_documents')->orderBy('id')->chunk(100, function ($documents): void {
            foreach ($documents as $document) {
                $segments = array_values(array_filter(
                    explode('/', trim((string) $document->folder_path, '/')),
                    static fn (string $segment): bool => $segment !== '',
                ));
                $parentId = null;
                $path = '';

                foreach ($segments as $segment) {
                    $path = $path === '' ? $segment : $path.'/'.$segment;
                    $parentKey = $parentId ?? 'root';
                    $folder = DB::table('documentation_folders')
                        ->where('scope_owner_key', $document->scope_owner_key)
                        ->where('path', $path)
                        ->first();

                    if ($folder === null) {
                        $folderId = (string) Str::uuid();
                        DB::table('documentation_folders')->insert([
                            'id' => $folderId,
                            'scope' => $document->scope,
                            'owner_user_id' => $document->owner_user_id,
                            'organization_id' => $document->organization_id,
                            'scope_owner_key' => $document->scope_owner_key,
                            'parent_id' => $parentId,
                            'parent_key' => $parentKey,
                            'name' => $segment,
                            'name_key' => mb_strtolower($segment),
                            'path' => $path,
                            'version' => 1,
                            'created_by' => $document->owner_user_id,
                            'updated_by' => null,
                            'deleted_at' => null,
                            'created_at' => $document->created_at,
                            'updated_at' => $document->updated_at,
                        ]);
                        $parentId = $folderId;
                    } else {
                        $parentId = $folder->id;
                    }
                }

                if ($parentId !== null) {
                    DB::table('documentation_documents')->where('id', $document->id)->update([
                        'folder_id' => $parentId,
                    ]);
                }
            }
        });
    }

    public function down(): void
    {
        Schema::table('documentation_documents', function (Blueprint $table): void {
            $table->dropForeign(['folder_id']);
            $table->dropIndex('documentation_document_folder_index');
            $table->dropColumn('folder_id');
        });
    }
};
