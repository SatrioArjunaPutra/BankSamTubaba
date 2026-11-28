<?php

namespace App\Http\Requests\Bentor;

use App\Enums\AlasanKendala;
use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class LaporKendalaRequest extends FormRequest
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
            'alasan' => ['required', Rule::enum(AlasanKendala::class)],
            // Kendala lain wajib dijelaskan agar bank sampah tahu langkah berikutnya
            'catatan' => ['required_if:alasan,lainnya', 'nullable', 'string', 'max:255'],
        ];
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['alasan' => 'alasan kendala', 'catatan' => 'catatan'];
    }
}
