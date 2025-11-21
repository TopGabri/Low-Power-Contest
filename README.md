# 🔋 Low-Power Contest — Leakage Power Minimization with PrimeTime

This project implements a **Tcl procedure** to reduce *post-synthesis leakage power* of digital circuits using **Synopsys PrimeTime**.
The core idea: **increase the threshold voltage (Vth)** of selected cells (LVT → HVT/SVT) **without violating the provided timing constraints**.

---

## 🚀 Objectives

* Minimize **leakage power** after synthesis
* Ensure **no timing violations** (slack ≥ 0)
* Automatically decide which cells to transform to **HVT** or **SVT**
* Handle circuits of realistic size efficiently

---

## 🧠 Key Idea

Cells differ in two important metrics:

* **Slack** → how much timing margin we have
* **Δleakage** → how much leakage we save by switching that cell to HVT/SVT

Blindly optimizing one leads to suboptimal choices:

| Strategy                          | Problem                                                   |
| --------------------------------- | --------------------------------------------------------- |
| Only pick **high slack** cells    | You may transform many cells but save very little leakage |
| Only pick **high Δleakage** cells | You save a lot per cell but transform very few            |

🔑 **Solution:** design a selection algorithm that balances both aspects.

---

## 📘 Algorithm Overview

### 1. Sort cells by increasing Δleakage

We want to consider the high-impact cells first.

### 2. Iterate over the list using a %-based partition

At each iteration:

1. Take the last **k%** of the current list → cells with highest Δleakage
2. Sort that subset by **descending slack**
3. Attempt to set:

   * First as many cells as possible to **HVT**
   * Then as many as possible (of the remainder) to **SVT**
4. Remove the processed subset and proceed

#### ⏱ Efficient Selection: Binary-Search-like step

To determine how many cells can be safely changed (without violating constraints), the algorithm:

* Tries half of the subset
* Then half of the remaining part
* And so on…
  If timing is violated, it rolls back the last step.

This allows scalability and logarithmic exploration.

---

## 📊 Adaptive Partition Choice (`k` values)

The subset size is defined via an array **K = [k₁, k₂, ..., kn]**.

Empirical method: every iteration processes **the same number of cells**.

Two strategies were tested:

### **Coarse-grained (7 intervals)**

```
[13, 16, 20, 25, 33, 50, 100]
```

### **Fine-grained (14 intervals)**

```
[6, 7, 8, 9, 10, 11, 12, 13, 16, 20, 25, 33, 50, 100]
```

The algorithm first performs partial runs with both and chooses the best one, then completes the full execution.

---

## 🛠 Tools & Technologies

* **Synopsys PrimeTime**
* **Tcl scripting**
* **Static timing analysis**
* Standard cell libraries with LVT/SVT/HVT variants

---

## 📈 Results

All evaluated test cases met their required savings, with many achieving **>80% leakage reduction**.

| Block | Required Savings | Achieved   | Status   |
| ----- | ---------------- | ---------- | -------- |
| c1908 | >50%             | **80.13%** | ✅ PASSED |
| c5315 | >50%             | **91.13%** | ✅ PASSED |
| c1908 | >80%             | **80.13%** | ✅ PASSED |
| c5315 | >80%             | **83.63%** | ✅ PASSED |
| c1908 | >55%             | **62.08%** | ✅ PASSED |
| ...   | ...              | ...        | ...      |

The algorithm proved **robust**, **fast**, and **consistent** across multiple circuits and constraint sets.


---

## 📁 Repository Contents

* `procedure.tcl` — main optimization algorithm
* `utils/` — helper functions (sorting, slack extraction, Δleakage computation)
* `examples/` — sample circuits and run scripts
* `docs/` — project report and analysis

---

## 🧑‍💻 Authors

**Group 37**

* Stefano Galati
* Gabriele Arcidiacono
* Emanuele Aquilia

---

![Tcl](https://img.shields.io/badge/Language-Tcl-blue)
![PrimeTime](https://img.shields.io/badge/Platform-Synopsys%20PrimeTime-green)
