/* One renderer for booking and workflow forms. Definitions and allowed values
   are fetched from the ODS; no metadata contains executable HTML or SQL. */
window.HairFixForm = class {
  constructor(container) { this.container = container; this.screen = null; }
  values() {
    return Object.fromEntries([...this.container.querySelectorAll('[name]')]
      .filter(control => !control.disabled).map(control => [control.name, control.value]));
  }
  render(screen, values = {}) {
    this.screen = screen;
    this.container.replaceChildren();
    for (const field of screen.fields) {
      const wrapper = document.createElement('div'); wrapper.className = 'field';
      const label = document.createElement('label'); label.htmlFor = 'field-' + field.fieldKey;
      label.textContent = field.label;
      const marker = document.createElement('span'); marker.dataset.requiredMarker = field.fieldKey;
      label.append(marker);
      const type = field.dataType;
      const control = document.createElement(type === 'select' ? 'select' : type === 'textarea' ? 'textarea' : 'input');
      if (control.tagName === 'INPUT') control.type = type === 'integer' ? 'number' : type;
      control.name = field.fieldKey; control.id = label.htmlFor; control.disabled = !field.editable;
      if (type === 'integer') control.step = '1';
      if (field.minimum !== null) control.min = field.minimum;
      if (field.maximum !== null) control.max = field.maximum;
      if (field.minDate) control.min = field.minDate;
      if (field.maxLength !== null) control.maxLength = field.maxLength;
      if (type === 'select') {
        control.add(new Option('Select ' + field.label.toLowerCase(), ''));
        for (const option of field.options || []) control.add(new Option(option.label, option.value));
      }
      control.value = values[field.fieldKey] ?? '';
      wrapper.append(label, control); this.container.append(wrapper);
    }
    this.container.oninput = () => this.validate();
    this.container.onchange = () => this.validate();
    this.validate();
  }
  validate() {
    const values = this.values();
    for (const field of this.screen?.fields || []) {
      const control = this.container.querySelector('[name="' + field.fieldKey + '"]');
      const when = field.requiredWhen;
      const condition = when && this.screen.fields.find(f => f.fieldKey === when.field)?.options
        ?.find(o => o.value === values[when.field])?.[when.optionFlag];
      control.required = field.editable && Boolean(field.required || condition);
      this.container.querySelector('[data-required-marker="' + field.fieldKey + '"]').textContent = control.required ? ' *' : '';
      let error = '';
      if (field.pattern && control.value) {
        try { if (!new RegExp('^(?:' + field.pattern + ')$', 'u').test(control.value.trim())) error = field.label + ': does not match the required format'; }
        catch { error = 'This validation rule is unavailable. Reload the form or contact the administrator.'; }
      }
      if (field.maxLength !== null && control.value.trim().length > field.maxLength) error = field.label + ': maximum length is ' + field.maxLength;
      control.setCustomValidity(error);
    }
  }
};
