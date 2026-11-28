<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Kendala terakhir yang dilaporkan bentor, agar pengelola tahu kenapa
     * penjemputan kembali perlu dijadwalkan.
     */
    public function up(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->string('kendala_alasan', 40)->nullable()->after('alasan_tolak');
            $table->string('kendala_catatan', 255)->nullable()->after('kendala_alasan');
            $table->timestamp('kendala_at')->nullable()->after('kendala_catatan');
        });
    }

    public function down(): void
    {
        Schema::table('penjemputan', function (Blueprint $table) {
            $table->dropColumn(['kendala_alasan', 'kendala_catatan', 'kendala_at']);
        });
    }
};
