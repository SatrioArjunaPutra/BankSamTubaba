<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Jam layanan yang diisi pengelola, mis. "Senin–Sabtu 08.00–15.00".
     */
    public function up(): void
    {
        Schema::table('bank_sampah', function (Blueprint $table) {
            $table->string('jam_buka', 120)->nullable()->after('no_hp_publik');
        });
    }

    public function down(): void
    {
        Schema::table('bank_sampah', function (Blueprint $table) {
            $table->dropColumn('jam_buka');
        });
    }
};
