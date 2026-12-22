// Injected by bench.py into each benchmark's start page. It starts the run where the suite
// needs a click, waits for the final score and posts it back to the harness on 127.0.0.1.
// The suites themselves are unmodified.
(() => {
  "use strict";
  const suite = document.currentScript.dataset.suite;
  const started = Date.now();

  function post(body) {
    body.suite = suite;
    body.seconds = Math.round((Date.now() - started) / 1000);
    body.userAgent = navigator.userAgent;
    return fetch("/__koru-bench/result", { method: "POST", body: JSON.stringify(body) }).catch(() => {});
  }

  function every(ms, check) {
    const timer = setInterval(() => {
      try {
        if (check()) clearInterval(timer);
      } catch (error) {
        clearInterval(timer);
        post({ error: String(error && error.stack || error) });
      }
    }, ms);
  }

  const visibleSection = () => document.querySelector("section.selected, main > section:not([hidden])");

  // A heartbeat, so a run that stalls says where.
  setInterval(() => {
    const visible = document.visibilityState;
    const button = document.getElementById("start-button");
    const section = visibleSection();
    const text = (button ? `start ${button.disabled ? "disabled" : "enabled"}; ` : "") +
      (window.__koruStart ? `startBenchmark ${window.__koruStart}; ` : "") +
      (section ? `section ${section.id}; ` : "") +
      (document.body && document.body.innerText || "").replace(/\s+/g, " ").trim().slice(0, 120);
    fetch("/__koru-bench/result", { method: "POST", body: JSON.stringify({ suite,
      progress: `${Math.round((Date.now() - started) / 1000)} s, ${location.hash || "no hash"}, ${visible}, "${text}"` }) }).catch(() => {});
  }, 30000);

  const geometricMean = values => Math.exp(values.reduce((sum, v) => sum + Math.log(v), 0) / values.length);

  const suites = {
    // Speedometer 3.1 starts by itself with ?startAutomatically and shows #summary when done.
    speedometer() {
      every(1000, () => {
        const number = document.getElementById("result-number");
        if (location.hash !== "#summary" || !number || !number.textContent.trim()) return false;
        const score = parseFloat(number.textContent);
        const confidence = (document.getElementById("confidence-number") || {}).textContent || "";
        post(Number.isFinite(score) ? { score, detail: confidence.trim() } : { error: "no score: " + number.textContent });
        return true;
      });
    },

    // JetStream 3 starts by itself with ?startAutomatically=true and fires JetStreamDone. Its
    // overall score is the geometric mean of every workload's score.
    jetstream() {
      let sent = false;
      const finish = () => {
        if (sent) return;
        sent = true;
        const results = globalThis.JetStream.resultsObject("simple");
        const scores = Object.values(results).map(r => r && r.Score).filter(s => Number.isFinite(s) && s > 0);
        if (!scores.length) return post({ error: "no workload scores" });
        const errors = globalThis.JetStream.errors || [];
        post({ score: geometricMean(scores), detail: `${scores.length} workloads`, errors: errors.length });
      };
      globalThis.addEventListener("JetStreamDone", finish);
      every(2000, () => {
        const js = globalThis.JetStream;
        if (js && js.errors && js.errors.length && !js.isDone) {
          post({ error: "JetStream errors: " + js.errors.slice(0, 3).map(String).join(" | ") });
          sent = true;
          return true;
        }
        if (js && js.isDone) { finish(); return true; }
        return false;
      });
    },

    // MotionMark 1.3 measures the frame rate first, then enables Start. We press it in code,
    // after a minute even if the button stays disabled (it waits for landscape orientation).
    motionmark() {
      every(500, () => {
        const button = document.getElementById("start-button");
        const waited = Date.now() - started > 60000;
        if (!window.benchmarkController || (!waited && (!button || button.disabled))) return false;
        window.__koruStart = "called";
        Promise.resolve(window.benchmarkController.startBenchmark())
          .then(() => { window.__koruStart = "returned"; })
          .catch(error => post({ error: "MotionMark didn't start: " + String(error && error.stack || error) }));
        // Safari can stay on the intro after the call: press the button itself then.
        setTimeout(() => {
          const section = visibleSection();
          if (button && section && section.id === "intro") {
            window.__koruStart += ", clicked";
            button.click();
          }
        }, 15000);
        every(2000, () => {
          const results = window.benchmarkRunnerClient && window.benchmarkRunnerClient.results;
          if (!results || !results._results) return false;
          const low = Number(results.scoreLowerBound), high = Number(results.scoreUpperBound);
          post({ score: Number(results.score), detail: `${low.toFixed(2)}–${high.toFixed(2)}` });
          return true;
        });
        return true;
      });
    },
  };

  const run = () => suites[suite]();
  if (document.readyState === "complete") run();
  else window.addEventListener("load", run);
})();
