<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Chat warga dengan bentor dalam satu penjemputan, agar nomor pribadi
     * bentor tidak perlu diberikan ke warga.
     */
    public function up(): void
    {
        Schema::create('pesan_jemput', function (Blueprint $table) {
            $table->id();
            $table->foreignId('penjemputan_id')->constrained('penjemputan')->cascadeOnDelete();
            $table->foreignId('pengirim_id')->constrained('users')->cascadeOnDelete();
            $table->string('isi', 500);
            $table->timestamp('dibaca_at')->nullable();
            $table->timestamps();

            $table->index(['penjemputan_id', 'id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('pesan_jemput');
    }
};
