import { Controller } from "@hotwired/stimulus";

const STREAM_CONTENT_TYPE = "text/vnd.turbo-stream.html";

// Lets the transaction list's tag picker create a tag that doesn't exist yet
// and apply it to the transaction. The tag is applied through the same
// endpoint as a row's toggle, whose stream refreshes the row's tag summary
// and adds the new tag's row to this list.
//
// The create targets are only rendered when the user may annotate the
// account; without them this controller does nothing.
export default class extends Controller {
  static targets = [
    "input",
    "createButton",
    "createLabel",
    "applyForm",
    "tagIdField",
    "error",
    "emptyState",
  ];

  static values = {
    createUrl: String,
    color: String,
    labelTemplate: String,
    errorMessage: String,
    applyErrorMessage: String,
  };

  connect() {
    this.onApplyEnd = (event) => this.#applyFinished(event);
    this.onFrameMissing = (event) => this.#applyResponseMissing(event);
    this.frame = this.element.closest("turbo-frame");

    if (this.hasApplyFormTarget) {
      this.applyFormTarget.addEventListener(
        "turbo:submit-end",
        this.onApplyEnd,
      );
    }
    this.frame?.addEventListener("turbo:frame-missing", this.onFrameMissing);
    this.update();
  }

  disconnect() {
    if (this.hasApplyFormTarget) {
      this.applyFormTarget.removeEventListener(
        "turbo:submit-end",
        this.onApplyEnd,
      );
    }
    this.frame?.removeEventListener("turbo:frame-missing", this.onFrameMissing);
  }

  update() {
    if (!this.hasCreateButtonTarget) return;

    const name = this.inputTarget.value.trim();
    const canCreate = name.length > 0 && !this.#nameExists(name);

    this.createButtonTarget.classList.toggle("hidden", !canCreate);
    this.createButtonTarget.classList.toggle("flex", canCreate);

    if (canCreate) {
      this.createLabelTarget.textContent = this.labelTemplateValue.replace(
        "__NAME__",
        name,
      );
      // list-filter shows "No tags found" when nothing matches; with a create
      // option on offer that reads as a contradiction, so hide it.
      this.#hideEmptyMessage();
    }

    this.#clearError();
  }

  // Enter creates only when the search matches no row at all; otherwise
  // list-filter keeps handling Enter to toggle the highlighted row.
  createOnEnter(event) {
    if (!this.hasCreateButtonTarget) return;
    if (this.createButtonTarget.classList.contains("hidden")) return;
    if (this.#hasVisibleRows) return;

    event.preventDefault();
    this.create();
  }

  async create() {
    if (this.creating || !this.hasCreateButtonTarget) return;

    const name = this.inputTarget.value.trim();
    if (!name) return;

    this.creating = true;
    this.createButtonTarget.disabled = true;
    this.#clearError();

    try {
      // A retry after a failed apply reuses the tag created the first time;
      // posting it again would fail as a duplicate name. Applying only adds,
      // so a retry can't remove a tag the first attempt did apply.
      let tagId = this.#createdTagId(name);
      if (!tagId) {
        const result = await this.#createTag(name);
        if (!result.id) {
          this.#showError(result.error || this.errorMessageValue);
          return;
        }

        tagId = String(result.id);
        this.created = { name, id: tagId };
      }

      this.tagIdFieldTarget.value = tagId;
      this.applying = true;
      this.htmlResponsePending = false;
      this.applyFormTarget.requestSubmit();
    } finally {
      this.creating = false;
      this.createButtonTarget.disabled = false;
    }
  }

  // A stream response applied the tag and renders its row. Anything else
  // failed: a network error, or an HTML response (an error page, or a
  // redirect such as an expired session) that Turbo then loads into the frame.
  #applyFinished(event) {
    if (!this.applying) return;
    this.applying = false;

    const { success, fetchResponse } = event.detail || {};
    const isStream = Boolean(
      fetchResponse?.contentType?.startsWith(STREAM_CONTENT_TYPE),
    );
    if (success && isStream) {
      this.#showFullList();
      return;
    }

    this.#showError(this.applyErrorMessageValue);
    this.htmlResponsePending = Boolean(fetchResponse) && !isStream;
  }

  // That HTML response has no matching frame, so Turbo (after submit-end)
  // would swap the picker for its generic "Content missing" message. Keep the
  // picker, which already explains what happened.
  #applyResponseMissing(event) {
    if (!this.htmlResponsePending) return;

    this.htmlResponsePending = false;
    event.preventDefault();
  }

  // Clears the search so the list shows every tag, with the new row on top
  // once the stream renders it, and keeps focus in the search for the next one.
  #showFullList() {
    this.inputTarget.value = "";
    this.inputTarget.dispatchEvent(new Event("input", { bubbles: true }));
    // list-filter may run before the stream adds the row and find nothing.
    this.#hideEmptyMessage();
    if (this.hasEmptyStateTarget) this.emptyStateTarget.classList.add("hidden");
    this.inputTarget.focus();
  }

  async #createTag(name) {
    try {
      const response = await fetch(this.createUrlValue, {
        method: "POST",
        headers: {
          Accept: "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')
            ?.content,
        },
        body: JSON.stringify({ tag: { name, color: this.colorValue } }),
      });
      const body = await response.json().catch(() => ({}));

      if (!response.ok || !body.id) {
        return { error: body.errors?.join(", ") || body.error || null };
      }
      return { id: body.id };
    } catch {
      return { error: null };
    }
  }

  #createdTagId(name) {
    if (this.created?.name.toLocaleLowerCase() !== name.toLocaleLowerCase()) {
      return null;
    }
    return this.created.id;
  }

  // Read from the rows themselves, so a tag created here counts at once.
  #nameExists(name) {
    const wanted = name.toLocaleLowerCase();
    return Array.from(
      this.element.querySelectorAll(".filterable-item[data-filter-name]"),
    ).some((row) => row.dataset.filterName.toLocaleLowerCase() === wanted);
  }

  get #hasVisibleRows() {
    return Array.from(this.element.querySelectorAll(".filterable-item")).some(
      (item) => item.style.display !== "none" && item.offsetParent !== null,
    );
  }

  #hideEmptyMessage() {
    this.element
      .querySelector("[data-list-filter-target='emptyMessage']")
      ?.classList.add("hidden");
  }

  #showError(message) {
    this.errorTarget.textContent = message;
    this.errorTarget.classList.remove("hidden");
  }

  #clearError() {
    if (!this.hasErrorTarget) return;

    this.errorTarget.textContent = "";
    this.errorTarget.classList.add("hidden");
  }
}
