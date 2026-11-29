/**
 * Validação de formulários em português, aplicada a todos os campos do app.
 *
 * Usa as regras nativas do HTML (required, minLength, maxLength, pattern, min, max, type)
 * e acrescenta regras extras por atributo:
 *   data-validate="phone"     telefone brasileiro com DDD
 *   data-validate="timezone"  fuso horário IANA válido
 *   data-match="<name>"       precisa ser igual ao campo <name> do mesmo formulário
 *   data-after="<name>"       precisa ser maior que o campo <name> (datas e horários)
 *   data-pattern-message      mensagem exibida quando o pattern não confere
 *   data-validate="cep"       CEP com 8 dígitos
 *   data-validate="in-list"   valor precisa existir na datalist do campo (ex.: cidades do IBGE)
 *   data-validate="pix"       chave PIX válida para o tipo em data-pix-type
 *   data-required-with="<name>" obrigatório quando o campo <name> estiver preenchido
 *   data-mask="phone"|"money"|"email"|"slug"|"cep" formata o valor enquanto a pessoa digita
 *
 * Os erros aparecem abaixo de cada campo, ao sair dele e ao tentar enviar o formulário.
 */
import { masks, type MaskName } from './masks';
import { pixKeyError, type PixKeyType } from './pix';

type Field = HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement;

const TEXT_TYPES = new Set(['text', 'search', 'email', 'tel', 'url', 'password']);
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
let installed = false;
let errorId = 0;

function isField(target: EventTarget | null): target is Field {
  if (
    !(target instanceof HTMLInputElement) &&
    !(target instanceof HTMLSelectElement) &&
    !(target instanceof HTMLTextAreaElement)
  )
    return false;
  if (target instanceof HTMLInputElement && ['hidden', 'button', 'submit', 'reset'].includes(target.type)) return false;
  return target.willValidate;
}

function isText(field: Field) {
  return field instanceof HTMLTextAreaElement || (field instanceof HTMLInputElement && TEXT_TYPES.has(field.type));
}

function sibling(field: Field, name: string) {
  const other = field.form?.elements.namedItem(name);
  return other instanceof HTMLInputElement || other instanceof HTMLSelectElement ? other : null;
}

function formatValue(field: Field, value: string) {
  if (field.type === 'date') {
    const [y, m, d] = value.split('-');
    return d ? `${d}/${m}/${y}` : value;
  }
  if (field.type === 'datetime-local') {
    const [date, time] = value.split('T');
    const [y, m, d] = date.split('-');
    return d ? `${d}/${m}/${y} ${time ?? ''}`.trim() : value;
  }
  return value;
}

function customError(field: Field): string {
  if (field instanceof HTMLSelectElement || (field instanceof HTMLInputElement && field.readOnly)) return '';
  const value = field.value;
  const trimmed = value.trim();

  if (isText(field) && field.type !== 'password') {
    if (field.required && value.length > 0 && !trimmed) return 'Preencha este campo (espaços não contam).';
    const min = field.minLength;
    if (min > 0 && trimmed.length > 0 && trimmed.length < min)
      return `Use pelo menos ${min} caracteres (você digitou ${trimmed.length}).`;
  }

  if (field.type === 'email' && trimmed && !EMAIL.test(trimmed))
    return 'Informe um e-mail válido, por exemplo voce@exemplo.com.';

  const rule = field.dataset.validate;
  if (rule === 'phone' && trimmed) {
    const digits = trimmed.replace(/\D/g, '');
    const local = digits.startsWith('55') && digits.length > 11 ? digits.slice(2) : digits;
    if (/[^\d\s()+.-]/.test(trimmed) || local.length < 10 || local.length > 11)
      return 'Informe um telefone válido com DDD, por exemplo (88) 99999-9999.';
  }
  if (rule === 'timezone' && trimmed) {
    try {
      new Intl.DateTimeFormat('pt-BR', { timeZone: trimmed });
    } catch {
      return 'Informe um fuso horário válido, por exemplo America/Fortaleza.';
    }
  }

  if (rule === 'cep' && trimmed && trimmed.replace(/\D/g, '').length !== 8)
    return 'Informe o CEP com 8 dígitos, por exemplo 63340-000.';

  // Valor precisa estar na lista ligada (datalist), ex.: municípios do IBGE.
  if (rule === 'in-list' && trimmed && field instanceof HTMLInputElement && field.list) {
    const options = Array.from(field.list.options).map((option) => option.value);
    const normalize = (text: string) =>
      text
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .toLowerCase()
        .replace(/\s+/g, ' ')
        .trim();
    if (options.length && !options.some((option) => normalize(option) === normalize(trimmed)))
      return field.dataset.listMessage || 'Escolha uma opção da lista.';
  }

  if (rule === 'pix' && trimmed) {
    const error = pixKeyError((field.dataset.pixType ?? '') as PixKeyType, trimmed);
    if (error) return error;
  }

  const requiredWith = field.dataset.requiredWith;
  if (requiredWith && !trimmed) {
    const other = sibling(field, requiredWith);
    if (other && other.value.trim()) return 'Preencha este campo para gerar o PIX corretamente.';
  }

  const match = field.dataset.match;
  if (match && value) {
    const other = sibling(field, match);
    if (other && other.value && other.value !== value) return 'As senhas precisam ser iguais.';
  }

  const after = field.dataset.after;
  if (after && value) {
    const other = sibling(field, after);
    // Horário de saída 00:00 significa meia-noite do fim do dia (24:00).
    const comparable = field.type === 'time' && value === '00:00' ? '24:00' : value;
    if (other && other.value && comparable <= other.value)
      return field.dataset.afterMessage ?? `Precisa ser depois de ${formatValue(field, other.value)}.`;
  }
  return '';
}

function nativeMessage(field: Field): string {
  const v = field.validity;
  if (v.valueMissing) {
    if (field instanceof HTMLSelectElement) return 'Selecione uma opção.';
    if (field.type === 'checkbox') return 'Marque esta opção para continuar.';
    if (field.type === 'file') return 'Escolha um arquivo.';
    return 'Preencha este campo.';
  }
  if (v.typeMismatch) {
    if (field.type === 'email') return 'Informe um e-mail válido, por exemplo voce@exemplo.com.';
    if (field.type === 'url') return 'Informe um endereço válido, começando com https://.';
    return 'Formato inválido.';
  }
  if (v.badInput) {
    if (field.type === 'number') return 'Digite apenas números.';
    if (field.type.startsWith('date') || field.type === 'time') return 'Data ou horário inválido.';
    return 'Valor inválido.';
  }
  if (field instanceof HTMLSelectElement) return 'Selecione uma opção válida.';
  if (v.tooShort) return `Use pelo menos ${field.minLength} caracteres (você digitou ${field.value.length}).`;
  if (v.tooLong) return `Use no máximo ${field.maxLength} caracteres.`;
  if (v.patternMismatch) return field.dataset.patternMessage || field.title || 'Formato inválido.';
  if (field instanceof HTMLTextAreaElement) return 'Valor inválido.';
  if (v.rangeUnderflow)
    return field.type === 'number'
      ? `O valor mínimo é ${field.min}.`
      : `Escolha a partir de ${formatValue(field, field.min)}.`;
  if (v.rangeOverflow)
    return field.type === 'number' ? `O valor máximo é ${field.max}.` : `Escolha até ${formatValue(field, field.max)}.`;
  if (v.stepMismatch) return field.type === 'number' ? 'Use um número inteiro.' : 'Valor fora do intervalo permitido.';
  return 'Valor inválido.';
}

function render(field: Field, message: string) {
  const anchor = field.closest('label') ?? field.parentElement;
  if (!anchor) return;
  let box = anchor.querySelector<HTMLElement>(':scope > .field-error');
  if (!message) {
    field.removeAttribute('aria-invalid');
    if (box) {
      const ids = (field.getAttribute('aria-describedby') ?? '').split(' ').filter((id) => id && id !== box!.id);
      if (ids.length) field.setAttribute('aria-describedby', ids.join(' '));
      else field.removeAttribute('aria-describedby');
      box.remove();
    }
    return;
  }
  field.setAttribute('aria-invalid', 'true');
  if (!box) {
    box = document.createElement('span');
    box.className = 'field-error';
    box.id = `field-error-${++errorId}`;
    box.setAttribute('role', 'alert');
    anchor.appendChild(box);
    const ids = field.getAttribute('aria-describedby');
    field.setAttribute('aria-describedby', ids ? `${ids} ${box.id}` : box.id);
  }
  box.textContent = message;
}

/** Atualiza a validade do campo; com `show`, também mostra/limpa a mensagem na tela. */
export function validateField(field: Field, show: boolean): boolean {
  field.setCustomValidity('');
  const custom = customError(field);
  if (custom) field.setCustomValidity(custom);
  const valid = field.validity.valid;
  const message = valid ? '' : custom || nativeMessage(field);
  field.setCustomValidity(message);
  if (show || valid) render(field, message);
  return valid;
}

function fieldsOf(form: HTMLFormElement) {
  return Array.from(form.elements).filter(isField);
}

/** Campos do mesmo formulário que dependem de `field` (data-match / data-after). */
function dependents(field: Field) {
  if (!field.form || !field.name) return [];
  return fieldsOf(field.form).filter(
    (other) =>
      other !== field &&
      (other.dataset.match === field.name ||
        other.dataset.after === field.name ||
        other.dataset.requiredWith === field.name),
  );
}

function countDigits(text: string) {
  return text.replace(/\D/g, '').length;
}

/**
 * Troca o valor de um campo de forma que o React perceba (campos controlados).
 * Atribuir field.value direto atualiza o "rastreador" do React e ele ignora o onChange,
 * perdendo o último caractere digitado.
 */
function setFieldValue(field: HTMLInputElement, value: string, notify = false) {
  if (field.value === value) return;
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')?.set;
  if (setter) setter.call(field, value);
  else field.value = value;
  if (notify) field.dispatchEvent(new Event('input', { bubbles: true }));
}

/** Aplica a máscara mantendo o cursor depois do mesmo número de dígitos. */
function applyMask(field: Field, event: Event) {
  if (!(field instanceof HTMLInputElement)) return;
  const mask = masks[field.dataset.mask as MaskName];
  if (!mask) return;
  if (field.dataset.mask === 'email' || field.dataset.mask === 'slug') {
    const caretFromEnd = field.value.length - (field.selectionStart ?? field.value.length);
    const formatted = mask.typing(field.value);
    if (formatted !== field.value) {
      setFieldValue(field, formatted);
      const position = Math.max(0, formatted.length - caretFromEnd);
      // Campos type="email" não aceitam posicionar o cursor; nesses o navegador o mantém no fim.
      if (document.activeElement === field && field.type !== 'email') field.setSelectionRange(position, position);
    }
    field.dataset.maskPrev = formatted;
    return;
  }
  let value = field.value;
  let caret = field.selectionStart ?? value.length;
  const inputType = (event as InputEvent).inputType ?? '';
  // Apagar um separador ( ) - não removeria nada; então apaga o dígito vizinho.
  const previous = field.dataset.maskPrev ?? '';
  if (
    inputType.startsWith('delete') &&
    countDigits(value) === countDigits(previous) &&
    value.length < previous.length
  ) {
    if (inputType === 'deleteContentBackward') {
      const before = value.slice(0, caret).replace(/\d(?=\D*$)/, '');
      value = before + value.slice(caret);
      caret = before.length;
    } else {
      const after = value.slice(caret).replace(/\d/, '');
      value = value.slice(0, caret) + after;
    }
  }
  const digitsBefore = countDigits(value.slice(0, caret));
  const formatted = mask.typing(value);
  setFieldValue(field, formatted);
  field.dataset.maskPrev = formatted;
  if (document.activeElement !== field) return;
  let position = formatted.length;
  if (digitsBefore < countDigits(formatted)) {
    let seen = 0;
    position = 0;
    while (position < formatted.length && seen < digitsBefore) {
      if (/\d/.test(formatted[position])) seen++;
      position++;
    }
  }
  field.setSelectionRange(position, position);
}

/** Formata os valores já preenchidos (ex.: telefone salvo como 88999998888). */
function formatPrefilled(root: ParentNode) {
  root.querySelectorAll<HTMLInputElement>('input[data-mask]').forEach((field) => {
    if (field.dataset.maskPrev === field.value) return;
    const mask = masks[field.dataset.mask as MaskName];
    if (!mask || document.activeElement === field) return;
    field.dataset.maskPrev = mask.blur(field.value);
    setFieldValue(field, field.dataset.maskPrev, true);
  });
}

const focusedForms = new WeakSet<HTMLFormElement | Document>();

export function installFormValidation() {
  if (installed || typeof document === 'undefined') return;
  installed = true;

  document.addEventListener(
    'invalid',
    (event) => {
      if (!isField(event.target)) return;
      event.preventDefault(); // troca o balão do navegador pela mensagem abaixo do campo
      const field = event.target;
      validateField(field, true);
      const scope = field.form ?? document;
      if (!focusedForms.has(scope)) {
        focusedForms.add(scope);
        field.focus({ preventScroll: true });
        field.scrollIntoView({ block: 'center', behavior: 'smooth' });
        setTimeout(() => focusedForms.delete(scope), 0);
      }
    },
    true,
  );

  document.addEventListener(
    'submit',
    (event) => {
      const form = event.target;
      if (!(form instanceof HTMLFormElement) || form.noValidate) return;
      const ok = fieldsOf(form)
        .map((field) => validateField(field, false))
        .every(Boolean);
      if (!ok) {
        event.preventDefault();
        event.stopImmediatePropagation();
        form.reportValidity();
      }
    },
    true,
  );

  const onEdit = (event: Event) => {
    if (!isField(event.target)) return;
    const field = event.target;
    if (event.type === 'input') applyMask(field, event);
    field.dataset.touched = 'true';
    // Enquanto há erro na tela, revalida a cada tecla para a mensagem sumir assim que corrigir.
    validateField(field, field.getAttribute('aria-invalid') === 'true');
    for (const other of dependents(field)) validateField(other, other.dataset.touched === 'true');
  };
  document.addEventListener('input', onEdit, true);
  document.addEventListener('change', onEdit, true);

  document.addEventListener(
    'focusout',
    (event) => {
      if (!isField(event.target)) return;
      const field = event.target;
      const mask = masks[field.dataset.mask as MaskName];
      if (mask && field.value && field instanceof HTMLInputElement) {
        field.dataset.maskPrev = mask.blur(field.value);
        setFieldValue(field, field.dataset.maskPrev, true);
      }
      if (field.dataset.touched !== 'true') return;
      validateField(field, true);
    },
    true,
  );

  formatPrefilled(document);
  new MutationObserver(() => formatPrefilled(document)).observe(document.documentElement, {
    childList: true,
    subtree: true,
  });

  document.addEventListener(
    'reset',
    (event) => {
      if (!(event.target instanceof HTMLFormElement)) return;
      for (const field of fieldsOf(event.target)) {
        delete field.dataset.touched;
        field.setCustomValidity('');
        render(field, '');
      }
    },
    true,
  );
}
