/*
 * Contoso.HealthGauge — standard PCF field control.
 * Draws a semicircular SVG gauge for cu_asset.cu_healthscore (0-100) and, when the field is
 * editable, a slider to change it. Read-only when the form/app disables the control, when
 * column security denies update, or when the maker sets allowEdit = "no".
 *
 * Lifecycle: init (once) -> updateView (every data/size/mode change) -> getOutputs (after we
 * call notifyOutputChanged) -> destroy (when the control is removed).
 */
import { IInputs, IOutputs } from "./generated/ManifestTypes";

const SVG_NS = "http://www.w3.org/2000/svg";
// Semicircle from (10,60) to (110,60), radius 50. With pathLength = 100 the dash length equals the score.
const ARC_PATH = "M 10 60 A 50 50 0 0 1 110 60";

type Band = "good" | "warning" | "critical" | "empty";

export class HealthGauge implements ComponentFramework.StandardControl<IInputs, IOutputs> {
    private context!: ComponentFramework.Context<IInputs>;
    private notifyOutputChanged!: () => void;

    private root!: HTMLDivElement;
    private valueArc!: SVGPathElement;
    private valueText!: SVGTextElement;
    private bandLabel!: HTMLSpanElement;
    private slider!: HTMLInputElement;

    private value: number | null = null;

    // Arrow functions keep "this" bound, and give us a stable reference to remove in destroy().
    private readonly onSliderInput = (): void => {
        // Live preview while dragging; do not notify the host on every pixel.
        this.render(this.clamp(Number(this.slider.value)), false);
    };

    private readonly onSliderChange = (): void => {
        this.value = this.clamp(Number(this.slider.value));
        this.notifyOutputChanged();          // host will call getOutputs()
    };

    /**
     * Called once. Build the DOM here; do not read data that can change (that is updateView's job).
     */
    public init(
        context: ComponentFramework.Context<IInputs>,
        notifyOutputChanged: () => void,
        state: ComponentFramework.Dictionary,
        container: HTMLDivElement
    ): void {
        this.context = context;
        this.notifyOutputChanged = notifyOutputChanged;

        // Ask the host to call updateView when the allocated width/height changes.
        context.mode.trackContainerResize(true);

        this.root = document.createElement("div");
        this.root.className = "cu-healthgauge";
        this.root.setAttribute("role", "meter");
        this.root.setAttribute("aria-valuemin", "0");
        this.root.setAttribute("aria-valuemax", "100");
        this.root.setAttribute("aria-label", this.str("HealthScore_Display_Key", "Health score"));

        // ----- SVG gauge -----
        const svg = document.createElementNS(SVG_NS, "svg");
        svg.setAttribute("viewBox", "0 0 120 70");
        svg.setAttribute("class", "cu-healthgauge__svg");
        svg.setAttribute("aria-hidden", "true");     // the meter role above carries the semantics

        const track = document.createElementNS(SVG_NS, "path");
        track.setAttribute("d", ARC_PATH);
        track.setAttribute("class", "cu-healthgauge__track");
        track.setAttribute("pathLength", "100");

        this.valueArc = document.createElementNS(SVG_NS, "path");
        this.valueArc.setAttribute("d", ARC_PATH);
        this.valueArc.setAttribute("class", "cu-healthgauge__value");
        this.valueArc.setAttribute("pathLength", "100");

        this.valueText = document.createElementNS(SVG_NS, "text");
        this.valueText.setAttribute("x", "60");
        this.valueText.setAttribute("y", "56");
        this.valueText.setAttribute("text-anchor", "middle");
        this.valueText.setAttribute("class", "cu-healthgauge__text");

        svg.appendChild(track);
        svg.appendChild(this.valueArc);
        svg.appendChild(this.valueText);

        // ----- Band label (colour is never the only signal: we also say it in words) -----
        this.bandLabel = document.createElement("span");
        this.bandLabel.className = "cu-healthgauge__band";

        // ----- Slider for editing -----
        this.slider = document.createElement("input");
        this.slider.type = "range";
        this.slider.min = "0";
        this.slider.max = "100";
        this.slider.step = "1";
        this.slider.className = "cu-healthgauge__slider";
        this.slider.setAttribute("aria-label", this.str("Slider_Label_Key", "Set health score"));
        this.slider.addEventListener("input", this.onSliderInput);
        this.slider.addEventListener("change", this.onSliderChange);

        this.root.appendChild(svg);
        this.root.appendChild(this.bandLabel);
        this.root.appendChild(this.slider);
        container.appendChild(this.root);
    }

    /**
     * Called when any property, the record, the control's mode or its size changes.
     * Must be idempotent and cheap: update the existing DOM, never rebuild it.
     */
    public updateView(context: ComponentFramework.Context<IInputs>): void {
        this.context = context;
        const score = context.parameters.healthScore;

        this.value = score.raw === null || score.raw === undefined ? null : this.clamp(score.raw);

        const securityDenies = score.security ? !score.security.editable : false;
        const makerDenies = context.parameters.allowEdit?.raw === "no";
        const readOnly = context.mode.isControlDisabled || securityDenies || makerDenies;

        this.slider.hidden = readOnly;
        this.slider.disabled = readOnly;
        this.root.classList.toggle("is-readonly", readOnly);

        // Responsive: respect the width the host gives us (-1 means "not known yet").
        const width = context.mode.allocatedWidth;
        this.root.style.maxWidth = width > 0 ? `${Math.min(width, 320)}px` : "320px";

        this.render(this.value, true);
    }

    /** Called by the host after notifyOutputChanged(). Return only bound properties. */
    public getOutputs(): IOutputs {
        return { healthScore: this.value ?? undefined };
    }

    /** Clean up listeners, timers and subscriptions. */
    public destroy(): void {
        this.slider.removeEventListener("input", this.onSliderInput);
        this.slider.removeEventListener("change", this.onSliderChange);
    }

    // ------------------------------------------------------------------ helpers

    private render(value: number | null, syncSlider: boolean): void {
        const band = this.bandFor(value);
        const shown = value ?? 0;

        this.valueArc.setAttribute("stroke-dasharray", `${shown} 100`);
        this.root.dataset.band = band;
        this.valueText.textContent = value === null ? "–" : this.context.formatting.formatInteger(value);
        this.bandLabel.textContent = this.str(`Band_${band}_Key`, band);

        if (value === null) {
            this.root.removeAttribute("aria-valuenow");
            this.root.setAttribute("aria-valuetext", this.str("Band_empty_Key", "No score"));
        } else {
            this.root.setAttribute("aria-valuenow", String(value));
            this.root.setAttribute("aria-valuetext", `${value} – ${this.bandLabel.textContent}`);
        }

        if (syncSlider) {
            this.slider.value = String(shown);
        }
    }

    private bandFor(value: number | null): Band {
        if (value === null) return "empty";
        const warning = this.context.parameters.warningThreshold?.raw ?? 60;
        const critical = this.context.parameters.criticalThreshold?.raw ?? 40;
        if (value < critical) return "critical";
        if (value < warning) return "warning";
        return "good";
    }

    private clamp(n: number): number {
        if (Number.isNaN(n)) return 0;
        return Math.max(0, Math.min(100, Math.round(n)));
    }

    /** Localised string with a fallback (the test harness can return the key itself). */
    private str(key: string, fallback: string): string {
        const s = this.context?.resources?.getString(key);
        return s && s !== key ? s : fallback;
    }
}
