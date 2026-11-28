<?php

namespace App\Http\Requests;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;

class KirimPesanJemputRequest extends FormRequest
{
    /**
     * Hak mengirim diperiksa di controller (peserta penjemputan dan statusnya).
     */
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
            'isi' => ['required', 'string', 'max:500'],
        ];
    }

    protected function prepareForValidation(): void
    {
        if (is_string($this->input('isi'))) {
            $this->merge(['isi' => trim($this->input('isi'))]);
        }
    }

    /**
     * @return array<string, string>
     */
    public function attributes(): array
    {
        return ['isi' => 'pesan'];
    }
}
