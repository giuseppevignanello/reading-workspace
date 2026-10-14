<?php

use App\Http\Controllers\AiController;
use App\Http\Controllers\AuthController;
use App\Http\Controllers\WorkspaceController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    Route::post('auth/register', [AuthController::class, 'register'])->middleware('throttle:auth-register');
    Route::post('auth/login', [AuthController::class, 'login'])->middleware('throttle:auth-login');
    Route::middleware(['auth:sanctum', 'tenant', 'throttle:workspace'])->group(function () {
        Route::post('auth/logout', [AuthController::class, 'logout']);
        Route::get('me', [AuthController::class, 'me']);
        Route::patch('me', [AuthController::class, 'update']);
        Route::delete('me', [WorkspaceController::class, 'deleteAccount']);
        Route::get('export', [WorkspaceController::class, 'export']);
        Route::get('documents', [WorkspaceController::class, 'documents']);
        Route::post('documents', [WorkspaceController::class, 'upload'])->middleware('throttle:uploads');
        Route::get('documents/{id}', [WorkspaceController::class, 'document']);
        Route::patch('documents/{id}', [WorkspaceController::class, 'updateDocument']);
        Route::delete('documents/{id}', [WorkspaceController::class, 'deleteDocument']);
        Route::get('documents/{id}/file', [WorkspaceController::class, 'file']);
        Route::post('documents/{id}/archive', [WorkspaceController::class, 'archive']);
        Route::post('documents/{id}/retry-extraction', [WorkspaceController::class, 'retry'])->middleware('throttle:retries');
        Route::post('captures', [WorkspaceController::class, 'capture'])->middleware('throttle:captures');
        Route::get('captures/{id}', [WorkspaceController::class, 'document']);
        Route::get('captures/{id}/status', [WorkspaceController::class, 'document']);
        Route::get('documents/{id}/progress', [WorkspaceController::class, 'progress']);
        Route::put('documents/{id}/progress', [WorkspaceController::class, 'saveProgress']);
        Route::get('highlights', [WorkspaceController::class, 'highlights']);
        Route::get('documents/{id}/highlights', [WorkspaceController::class, 'highlights']);
        Route::post('documents/{id}/highlights', [WorkspaceController::class, 'createHighlight']);
        Route::patch('highlights/{id}', [WorkspaceController::class, 'updateHighlight']);
        Route::delete('highlights/{id}', [WorkspaceController::class, 'deleteHighlight']);
        Route::get('notes', [WorkspaceController::class, 'notes']);
        Route::post('notes', [WorkspaceController::class, 'createNote']);
        Route::patch('notes/{id}', [WorkspaceController::class, 'updateNote']);
        Route::delete('notes/{id}', [WorkspaceController::class, 'deleteNote']);
        Route::get('collections', [WorkspaceController::class, 'collections']);
        Route::post('collections', [WorkspaceController::class, 'createCollection']);
        Route::patch('collections/{id}', [WorkspaceController::class, 'updateCollection']);
        Route::delete('collections/{id}', [WorkspaceController::class, 'deleteCollection']);
        Route::get('tags', [WorkspaceController::class, 'tags']);
        Route::post('tags', [WorkspaceController::class, 'createTag']);
        Route::match(['get', 'post'], 'search', [WorkspaceController::class, 'search']);
        Route::get('sync', [WorkspaceController::class, 'syncPull']);
        Route::post('sync', [WorkspaceController::class, 'syncPush'])->middleware('throttle:sync');
        Route::post('ai/ask', [AiController::class, 'ask'])->middleware('throttle:ai');
        Route::post('ai/summarize', [AiController::class, 'summarize'])->middleware('throttle:ai');
        Route::get('ai/conversations/{id}', [AiController::class, 'conversation']);
    });
});
