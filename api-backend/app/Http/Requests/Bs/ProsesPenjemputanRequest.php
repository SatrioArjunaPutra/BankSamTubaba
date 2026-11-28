<?php

namespace App\Http\Requests\Bs;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

/**
 * PATCH /bs/penjemputan/{id}: {aksi: jadwalkan|tolak|jadwal_ulang|batalkan, armada_id?, jadwal_at?, alasan?}
 */
class ProsesPenjemputanRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, ValidationRule|array<mixed>|string>
     */
    public function rules(): array
    {
        return [
            // tolak: permintaan baru; jadwal_ulang & batalkan: yang sudah dijadwalkan
            'aksi' => ['required', 'in:jadwalkan,tolak,jadwal_ulang,batalkan'],
            'armada_id' => ['required_if:aksi,jadwalkan,jadwal_ulang', 'nullable', 'integer'],
            'jadwal_at' => ['required_if:aksi,jadwalkan,jadwal_ulang', 'nullable', 'date'],
            'alasan' => ['required_if:aksi,tolak,batalkan', 'nullable', 'string', 'max:255'],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['armada_id' => 'armada', 'jadwal_at' => 'jadwal', 'alasan' => 'alasan'];
    }
}
