"""Generate publication-grade matplotlib performance charts from Locust & GKE CSV outputs."""

from pathlib import Path
import pandas as pd
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT_DIR = Path(__file__).resolve().parent.parent
RESULTS_DIR = ROOT_DIR / "locust" / "results"
CHARTS_DIR = ROOT_DIR / "docs" / "charts"
CHARTS_DIR.mkdir(parents=True, exist_ok=True)

plt.rcParams.update(
    {
        "font.family": "sans-serif",
        "font.sans-serif": ["DejaVu Sans", "Helvetica", "Arial"],
        "axes.edgecolor": "#cbd5e1",
        "axes.linewidth": 0.8,
        "grid.color": "#e2e8f0",
        "grid.linestyle": "--",
        "grid.linewidth": 0.6,
    }
)


def _read_agg(stage_prefix: str) -> dict:
    df = pd.read_csv(RESULTS_DIR / f"{stage_prefix}_stats.csv")
    agg = df[df["Name"] == "Aggregated"].iloc[0]
    req_cnt = float(agg["Request Count"])
    fail_cnt = float(agg["Failure Count"])
    err_pct = (fail_cnt / req_cnt * 100.0) if req_cnt > 0 else 0.0
    return {
        "rps": float(agg["Requests/s"]),
        "median_ms": float(agg["Median Response Time"]),
        "avg_ms": float(agg["Average Response Time"]),
        "p95_ms": float(agg["95%"]),
        "p99_ms": float(agg["99%"]),
        "err_pct": err_pct,
        "requests": int(req_cnt),
        "failures": int(fail_cnt),
    }


def plot_latency_and_throughput():
    stages = [
        ("stage1_baseline", "Stage 1\nGKE Baseline\n(10 users)"),
        ("stage2_moderate", "Stage 2\nGKE Moderate\n(50 users)"),
        ("stage3_peak_hpa", "Stage 3\nGKE Peak/HPA\n(150 users)"),
        ("stage4_cloudfunction", "Stage 4\nCloud Func.\n(40 users)"),
    ]
    labels, rps, med, p95, p99 = [], [], [], [], []
    for key, label in stages:
        csv_path = RESULTS_DIR / f"{key}_stats.csv"
        if not csv_path.exists():
            continue
        m = _read_agg(key)
        labels.append(label)
        rps.append(m["rps"])
        med.append(m["median_ms"])
        p95.append(m["p95_ms"])
        p99.append(m["p99_ms"])

    x = list(range(len(labels)))
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11.2, 4.3), dpi=300)

    bars = ax1.bar(x, rps, width=0.52, color=["#2563eb", "#1d4ed8", "#1e3a8a", "#7c3aed"])
    ax1.set_title("Sustained Throughput by Workload Stage", fontsize=11, fontweight="bold", pad=10)
    ax1.set_ylabel("Throughput (Requests / sec)", fontsize=9.5)
    ax1.set_xticks(x)
    ax1.set_xticklabels(labels, fontsize=8.5)
    ax1.grid(axis="y", alpha=0.8)
    ax1.set_axisbelow(True)
    for b, val in zip(bars, rps):
        ax1.text(
            b.get_x() + b.get_width() / 2,
            val + max(rps) * 0.02,
            f"{val:.1f}",
            ha="center",
            va="bottom",
            fontsize=8.5,
            fontweight="bold",
            color="#0f172a",
        )
    ax1.set_ylim(0, max(rps) * 1.18 if rps else 10)

    w = 0.25
    ax2.bar([i - w for i in x], med, width=w, label="Median (p50)", color="#0ea5e9")
    ax2.bar(x, p95, width=w, label="p95", color="#f59e0b")
    ax2.bar([i + w for i in x], p99, width=w, label="p99", color="#e11d48")
    ax2.set_title("Response Latency Percentiles (ms)", fontsize=11, fontweight="bold", pad=10)
    ax2.set_ylabel("Response Time (ms)", fontsize=9.5)
    ax2.set_xticks(x)
    ax2.set_xticklabels(labels, fontsize=8.5)
    ax2.legend(frameon=True, fontsize=8.3, loc="upper center", ncol=3)
    ax2.grid(axis="y", alpha=0.8)
    ax2.set_axisbelow(True)
    top_lat = max(p99) if p99 else 100
    ax2.set_ylim(0, top_lat * 1.28)

    fig.tight_layout(pad=1.6)
    fig.savefig(CHARTS_DIR / "latency_throughput.png", dpi=300)
    plt.close(fig)


def plot_hpa_timeline():
    k8s_path = RESULTS_DIR / "k8s_metrics.csv"
    if not k8s_path.exists():
        return
    df = pd.read_csv(k8s_path)
    if df.empty:
        return

    fig, ax1 = plt.subplots(figsize=(10.5, 4.2), dpi=300)

    t_min = df["elapsed_sec"] / 60.0
    l1 = ax1.plot(
        t_min,
        df["backend_cpu_m"],
        color="#1d4ed8",
        linewidth=2.0,
        label="mia-backend Total CPU (mCPU)",
    )
    ax1.fill_between(t_min, df["backend_cpu_m"], color="#dbeafe", alpha=0.55)
    ax1.set_xlabel("Experiment Elapsed Time (minutes)", fontsize=9.5)
    ax1.set_ylabel("mia-backend CPU Usage (millicores)", fontsize=9.5, color="#1d4ed8")
    ax1.tick_params(axis="y", labelcolor="#1d4ed8")
    ax1.grid(True, alpha=0.75)

    ax2 = ax1.twinx()
    l2 = ax2.step(
        t_min,
        df["backend_replicas"],
        where="post",
        color="#dc2626",
        linewidth=2.3,
        label="Ready mia-backend Pods (HPA 1–5)",
    )
    ax2.set_ylabel("Active mia-backend Replicas", fontsize=9.5, color="#dc2626")
    ax2.tick_params(axis="y", labelcolor="#dc2626")
    max_rep = max(5, int(df["backend_replicas"].max()) + 1)
    ax2.set_ylim(0, max_rep)
    ax2.set_yticks(range(0, max_rep + 1))

    # Shade workload stages cleanly
    stage_colors = {
        "stage1_baseline": ("#eff6ff", "Stage 1 (10u)"),
        "stage2_moderate": ("#f0fdf4", "Stage 2 (50u)"),
        "stage3_peak_hpa": ("#fef2f2", "Stage 3 (150u)"),
        "cooldown": ("#f8fafc", "Cooldown"),
    }
    for stage, grp in df.groupby("stage", sort=False):
        if stage in stage_colors:
            color, lbl = stage_colors[stage]
            x0, x1 = grp["elapsed_sec"].min() / 60.0, grp["elapsed_sec"].max() / 60.0
            ax1.axvspan(x0, x1, color=color, alpha=0.35, zorder=0)
            ax1.text(
                (x0 + x1) / 2.0,
                df["backend_cpu_m"].max() * 1.04 if df["backend_cpu_m"].max() > 0 else 50,
                lbl,
                ha="center",
                va="bottom",
                fontsize=8,
                color="#334155",
                fontweight="bold",
            )

    ax1.set_ylim(0, max(120, df["backend_cpu_m"].max() * 1.16))
    lines = l1 + l2
    labels = [line.get_label() for line in lines]
    ax1.legend(
        lines,
        labels,
        bbox_to_anchor=(0.5, 1.02),
        loc="lower center",
        ncol=2,
        fontsize=8.5,
        frameon=True,
    )
    plt.title(
        "GKE Horizontal Pod Autoscaler (HPA) Response & CPU Utilization Over Time",
        fontsize=11,
        fontweight="bold",
        pad=28,
    )
    fig.tight_layout(pad=1.4)
    fig.savefig(CHARTS_DIR / "hpa_scaling_timeline.png", dpi=300)
    plt.close(fig)


def plot_endpoint_breakdown():
    peak_csv = RESULTS_DIR / "stage3_peak_hpa_stats.csv"
    if not peak_csv.exists():
        return
    df = pd.read_csv(peak_csv)
    ep = df[df["Name"] != "Aggregated"].copy()
    if ep.empty:
        return
    ep = ep.sort_values("Average Response Time", ascending=True)

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(11.2, 4.3), dpi=300)

    y_pos = list(range(len(ep)))
    ax1.barh(y_pos, ep["Median Response Time"], height=0.55, color="#0284c7", label="Median (ms)")
    ax1.barh(
        y_pos,
        ep["95%"] - ep["Median Response Time"],
        left=ep["Median Response Time"],
        height=0.55,
        color="#fbbf24",
        label="p95 Tail Spread (ms)",
    )
    ax1.set_yticks(y_pos)
    ax1.set_yticklabels(ep["Name"], fontsize=8.2)
    ax1.set_xlabel("Response Time at Peak Load (ms)", fontsize=9.2)
    ax1.set_xlim(0, max(140, float(ep["95%"].max()) * 1.18))
    ax1.set_title("Per-Endpoint Latency (Stage 3: 150 Concurrent Users)", fontsize=10.2, fontweight="bold", pad=24)
    ax1.legend(fontsize=8, bbox_to_anchor=(0.5, 1.01), loc="lower center", ncol=2, frameon=True)
    ax1.grid(axis="x", alpha=0.8)
    ax1.set_axisbelow(True)

    stages = [
        ("stage1_baseline", "Stage 1\n(10u)"),
        ("stage2_moderate", "Stage 2\n(50u)"),
        ("stage3_peak_hpa", "Stage 3\n(150u)"),
        ("stage4_cloudfunction", "Stage 4\n(CF 40u)"),
    ]
    s_labels, err_rates, totals = [], [], []
    for key, label in stages:
        p = RESULTS_DIR / f"{key}_stats.csv"
        if p.exists():
            m = _read_agg(key)
            s_labels.append(label)
            err_rates.append(m["err_pct"])
            totals.append(m["requests"])

    sx = list(range(len(s_labels)))
    bars = ax2.bar(sx, err_rates, width=0.45, color="#16a34a")
    ax2.set_xticks(sx)
    ax2.set_xticklabels(s_labels, fontsize=8.5)
    ax2.set_ylabel("HTTP Error Rate (%)", fontsize=9.2)
    ax2.set_title("Error Rate Across All Benchmark Stages", fontsize=10.2, fontweight="bold", pad=10)
    ax2.set_ylim(0, max(1.0, max(err_rates) * 1.4 if err_rates else 1.0))
    ax2.grid(axis="y", alpha=0.8)
    ax2.set_axisbelow(True)
    for b, er, tot in zip(bars, err_rates, totals):
        ax2.text(
            b.get_x() + b.get_width() / 2,
            er + 0.03,
            f"{er:.2f}%\n({tot:,} req)",
            ha="center",
            va="bottom",
            fontsize=8,
            color="#0f172a",
        )

    fig.tight_layout(pad=1.5)
    fig.savefig(CHARTS_DIR / "error_rate_and_endpoints.png", dpi=300)
    plt.close(fig)


if __name__ == "__main__":
    plot_latency_and_throughput()
    plot_hpa_timeline()
    plot_endpoint_breakdown()
    print(f"Generated charts in {CHARTS_DIR}")
