# 一阶 PLL MATLAB 代码详解

本文对应脚本：

`matlab/first_order_pll_sine_pd_demo.m`

脚本目标是搭建一个最简单的一阶锁相环浮点仿真：

- 输入信号：`5 MHz` 正弦波
- 采样率：`50 MHz`
- 鉴相器：正弦鉴相器
- 环路滤波器：一阶 IIR 低通
- NCO 初始频率：`4.90 MHz`
- 目标：观察 NCO 如何被拉到输入信号频率附近

---

## 1. 一阶 PLL 的整体结构

本脚本中的锁相环结构可以写成：

```text
输入正弦信号
    |
    v
正弦鉴相器
    |
    v
低通滤波器
    |
    v
NCO 相位累加器
    |
    v
本振反馈到鉴相器
```

对应数学关系为：

$$
x[n] = \sin(\theta_i[n])
$$

$$
pd_{\text{raw}}[n]
= x[n]\cos(\theta_o[n])
$$

$$
pd_{\text{lpf}}[n]
= \text{LPF}\{pd_{\text{raw}}[n]\}
$$

$$
\theta_o[n+1]
= \theta_o[n]
+ \omega_{\text{nco0}}
+ K_{\text{loop}}pd_{\text{lpf}}[n]
$$

---

## 2. 清空环境

脚本开头：

```matlab
clear; clc; close all;
```

含义：

- `clear`：清空工作区变量
- `clc`：清空命令行窗口
- `close all`：关闭已有图窗

这样做是为了避免之前运行留下的变量或图窗影响本次仿真。

---

## 3. 设置采样率和输入频率

```matlab
fs = 50e6;
fin = 5e6;
```

其中：

$$
f_s = 50\,\text{MHz}
$$

$$
f_{\text{in}} = 5\,\text{MHz}
$$

采样率是输入频率的 10 倍：

$$
\frac{f_s}{f_{\text{in}}}
= \frac{50\,\text{MHz}}{5\,\text{MHz}}
= 10
$$

所以每个输入正弦周期有 10 个采样点。

这对第一个 PLL 仿真实验来说比较直观，波形不会太稀疏。

---

## 4. 设置 NCO 自由振荡频率

```matlab
f_nco0 = 4.90e6;
```

`f_nco0` 是 NCO 在没有环路控制时的频率。

这里故意设置为：

$$
f_{\text{nco0}} = 4.90\,\text{MHz}
$$

而输入信号是：

$$
f_{\text{in}} = 5\,\text{MHz}
$$

所以初始频偏为：

$$
\Delta f
= f_{\text{in}} - f_{\text{nco0}}
= 100\,\text{kHz}
$$

这个频偏用于观察锁相环如何把 NCO 频率从 `4.90 MHz` 拉到 `5 MHz`。

---

## 5. 设置仿真时间和时间轴

```matlab
sim_time = 120e-6;
N = round(sim_time * fs);
n = 0:N-1;
t = n / fs;
```

仿真总时长：

$$
T_{\text{sim}} = 120\,\mu s
$$

总采样点数：

$$
N = T_{\text{sim}} f_s
$$

代入：

$$
N = 120\times 10^{-6} \times 50\times 10^6
$$

$$
N = 6000
$$

`n` 是离散采样点序号：

$$
n = 0,1,2,\dots,N-1
$$

`t` 是每个采样点对应的真实时间：

$$
t[n] = \frac{n}{f_s}
$$

---

## 6. 设置初始相位

```matlab
input_phase0 = deg2rad(60);
nco_phase0 = 0;
```

输入初始相位：

$$
\theta_{i0} = 60^\circ
$$

NCO 初始相位：

$$
\theta_{o0} = 0
$$

这样一开始输入信号和 NCO 之间存在明显相位差，方便观察相位误差如何收敛。

---

## 7. 设置低通滤波器截止频率

```matlab
lpf_fc = 1.0e6;
```

鉴相器使用相乘结构：

$$
\sin(\theta_i)\cos(\theta_o)
=
\frac{1}{2}\sin(\theta_i-\theta_o)
+
\frac{1}{2}\sin(\theta_i+\theta_o)
$$

如果输入和 NCO 都在 `5 MHz` 附近，那么：

$$
\theta_i+\theta_o
$$

对应的频率约为：

$$
5\,\text{MHz} + 5\,\text{MHz}
= 10\,\text{MHz}
$$

低通滤波器的目的就是滤除这个 `10 MHz` 和频项。

这里设置：

$$
f_c = 1\,\text{MHz}
$$

这个截止频率明显低于 `10 MHz`，所以能压制和频项；同时又不至于太低，环路还能较快响应。

---

## 8. 设置环路增益

```matlab
loop_gain = 0.12;
```

`loop_gain` 把低通后的鉴相误差转换为 NCO 相位增量修正量：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
+
K_{\text{loop}}pd_{\text{lpf}}[n]
$$

其中：

$$
K_{\text{loop}} = 0.12
$$

初始频偏为：

$$
\Delta f = 100\,\text{kHz}
$$

对应每拍相位增量差：

$$
\Delta \omega
= 2\pi\frac{\Delta f}{f_s}
= 2\pi\frac{100\times 10^3}{50\times 10^6}
\approx 0.01257
$$

锁定后需要：

$$
K_{\text{loop}}pd_{\text{lpf,ss}}
\approx 0.01257
$$

所以：

$$
pd_{\text{lpf,ss}}
\approx \frac{0.01257}{0.12}
\approx 0.1047
$$

又因为正弦鉴相器低通后近似为：

$$
pd_{\text{lpf}}
\approx \frac{1}{2}\sin(\theta_e)
$$

所以稳态相位误差约为：

$$
\theta_{e,\text{ss}}
\approx \arcsin(2\times 0.1047)
\approx 12.1^\circ
$$

---

## 9. 产生输入信号

```matlab
input_phase = 2*pi*fin*t + input_phase0;
input_sig = sin(input_phase);
```

输入相位为：

$$
\theta_i[n]
= 2\pi f_{\text{in}}t[n] + \theta_{i0}
$$

输入信号为：

$$
x[n]
= \sin(\theta_i[n])
$$

这里 `input_phase` 是输入信号的真实相位轨迹。

---

## 10. 初始化环路变量

```matlab
nco_phase = zeros(1, N);
nco_sin = zeros(1, N);
nco_cos = zeros(1, N);
pd_raw = zeros(1, N);
pd_lpf = zeros(1, N);
phase_err = zeros(1, N);
inst_freq = zeros(1, N);
```

这些数组用于保存每个采样点的状态。

| 变量 | 含义 |
| --- | --- |
| `nco_phase` | NCO 相位 |
| `nco_sin` | NCO 正弦输出 |
| `nco_cos` | NCO 余弦输出 |
| `pd_raw` | 鉴相器原始输出 |
| `pd_lpf` | 鉴相器输出低通后的结果 |
| `phase_err` | 输入相位减 NCO 相位 |
| `inst_freq` | NCO 瞬时频率 |

---

## 11. 计算 NCO 自由振荡相位增量

```matlab
nco_phase(1) = nco_phase0;
w_nco0 = 2*pi*f_nco0/fs;
```

NCO 初始相位：

$$
\theta_o[0] = 0
$$

NCO 自由振荡频率对应的每拍相位增量：

$$
\omega_{\text{nco0}}
=
2\pi\frac{f_{\text{nco0}}}{f_s}
$$

代入：

$$
\omega_{\text{nco0}}
=
2\pi\frac{4.90\times 10^6}{50\times 10^6}
$$

$$
\omega_{\text{nco0}}
\approx 0.6158\,\text{rad/sample}
$$

意思是：

> 如果没有环路控制，NCO 每个采样点相位增加约 `0.6158 rad`。

---

## 12. 一阶 IIR 低通滤波器

```matlab
alpha = 1 - exp(-2*pi*lpf_fc/fs);
```

滤波器公式为：

$$
y[n] = y[n-1] + \alpha(x[n]-y[n-1])
$$

也可以写成：

$$
y[n] = (1-\alpha)y[n-1] + \alpha x[n]
$$

其中：

- $x[n]$ 是滤波器输入，即 `pd_raw`
- $y[n]$ 是滤波器输出，即 `pd_lpf`

`alpha` 与截止频率近似关系为：

$$
\alpha
= 1-e^{-2\pi f_c/f_s}
$$

当 `alpha` 小时，滤波更强，但响应更慢。

当 `alpha` 大时，响应更快，但高频残留更多。

---

## 13. 主循环整体逻辑

```matlab
for k = 1:N-1
    ...
end
```

PLL 是反馈系统，当前采样点的 NCO 相位会影响鉴相器输出，而鉴相器输出又会影响下一采样点的 NCO 相位。

所以主循环必须逐点迭代。

每一轮循环完成以下动作：

1. 根据当前 NCO 相位产生本振
2. 输入信号与 NCO 余弦相乘鉴相
3. 对鉴相输出做低通
4. 根据低通结果修正 NCO 相位增量
5. 累加得到下一拍 NCO 相位
6. 记录瞬时频率和相位误差

---

## 14. 产生 NCO 输出

```matlab
nco_sin(k) = sin(nco_phase(k));
nco_cos(k) = cos(nco_phase(k));
```

NCO 由当前相位产生两路输出：

$$
\sin(\theta_o[n])
$$

和：

$$
\cos(\theta_o[n])
$$

其中：

- `nco_sin` 用来和输入波形对比
- `nco_cos` 用来做正弦鉴相

---

## 15. 正弦鉴相器

```matlab
pd_raw(k) = input_sig(k) * nco_cos(k);
```

展开：

$$
pd_{\text{raw}}[n]
=
\sin(\theta_i[n])\cos(\theta_o[n])
$$

使用三角恒等式：

$$
\sin A\cos B
=
\frac{1}{2}\sin(A-B)
+
\frac{1}{2}\sin(A+B)
$$

得到：

$$
pd_{\text{raw}}[n]
=
\frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
+
\frac{1}{2}\sin(\theta_i[n]+\theta_o[n])
$$

第一项：

$$
\frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
$$

是相位误差信息。

第二项：

$$
\frac{1}{2}\sin(\theta_i[n]+\theta_o[n])
$$

是高频和频项，约为 `10 MHz`。

---

## 16. 低通滤波鉴相输出

```matlab
if k == 1
    pd_lpf(k) = alpha * pd_raw(k);
else
    pd_lpf(k) = pd_lpf(k-1) + alpha * (pd_raw(k) - pd_lpf(k-1));
end
```

这段代码实现：

$$
pd_{\text{lpf}}[n]
=
pd_{\text{lpf}}[n-1]
+
\alpha
\left(
pd_{\text{raw}}[n]
-
pd_{\text{lpf}}[n-1]
\right)
$$

低通之后：

$$
pd_{\text{lpf}}[n]
\approx
\frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
$$

在锁定附近，相位误差较小，有：

$$
\sin(\theta_e) \approx \theta_e
$$

因此：

$$
pd_{\text{lpf}}[n]
\approx
\frac{1}{2}\theta_e[n]
$$

---

## 17. 根据误差修正 NCO 相位增量

```matlab
inst_w = w_nco0 + loop_gain * pd_lpf(k);
```

这一步是 PLL 负反馈的核心。

没有控制时：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
$$

加入环路控制后：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
+
K_{\text{loop}}pd_{\text{lpf}}[n]
$$

如果 NCO 跑慢了，输入相位会逐渐领先 NCO，相位误差产生控制量，把 NCO 频率拉高。

如果 NCO 跑快了，相位误差方向相反，控制量把 NCO 频率拉低。

---

## 18. NCO 相位累加

```matlab
nco_phase(k+1) = nco_phase(k) + inst_w;
```

NCO 本质上就是相位累加器：

$$
\theta_o[n+1]
=
\theta_o[n]
+
\omega_{\text{inst}}[n]
$$

后续 FPGA 实现时，这一步会变成相位累加寄存器：

```verilog
phase_acc <= phase_acc + freq_word + correction_word;
```

---

## 19. 计算 NCO 瞬时频率

```matlab
inst_freq(k) = inst_w * fs / (2*pi);
```

由：

$$
\omega = 2\pi\frac{f}{f_s}
$$

可得：

$$
f = \omega \frac{f_s}{2\pi}
$$

所以：

$$
f_{\text{inst}}[n]
=
\omega_{\text{inst}}[n]\frac{f_s}{2\pi}
$$

这个变量用于观察 NCO 是否被拉到 `5 MHz`。

---

## 20. 计算相位误差

```matlab
phase_err(k) = mod(input_phase(k) - nco_phase(k) + pi, 2*pi) - pi;
```

相位误差定义为：

$$
\theta_e[n]
=
\theta_i[n]-\theta_o[n]
$$

但相位会不断累加，直接相减可能变成很大的数。

因此这里把误差包裹到：

$$
[-\pi,\pi]
$$

公式：

$$
\theta_{e,\text{wrap}}
=
\text{mod}(\theta_e+\pi,2\pi)-\pi
$$

这只是为了画图观察，并不是环路内部必须的计算。

---

## 21. 补算最后一个采样点

```matlab
nco_sin(N) = sin(nco_phase(N));
nco_cos(N) = cos(nco_phase(N));
pd_raw(N) = input_sig(N) * nco_cos(N);
pd_lpf(N) = pd_lpf(N-1) + alpha * (pd_raw(N) - pd_lpf(N-1));
inst_freq(N) = (w_nco0 + loop_gain * pd_lpf(N)) * fs / (2*pi);
phase_err(N) = mod(input_phase(N) - nco_phase(N) + pi, 2*pi) - pi;
```

主循环运行到 `N-1`，因为里面要计算：

```matlab
nco_phase(k+1)
```

所以最后一个点的其他输出量需要单独补齐。

这样所有数组长度都是 `N`，方便画图。

---

## 22. 鉴相器输出频谱分析

```matlab
fft_len = 2^nextpow2(N);
freq_axis = (0:fft_len/2-1) * fs / fft_len;
win = 0.5 - 0.5*cos(2*pi*(0:N-1)/(N-1));
```

`fft_len` 是 FFT 点数，取大于等于 `N` 的 2 的整数次幂。

`freq_axis` 是频率轴。

`win` 是 Hann 窗，用于减少频谱泄漏。

```matlab
pd_raw_fft = abs(fft(pd_raw .* win, fft_len));
pd_lpf_fft = abs(fft(pd_lpf .* win, fft_len));
```

分别计算：

- 鉴相器原始输出频谱
- 低通后输出频谱

```matlab
pd_raw_fft_db = 20*log10(pd_raw_fft(1:fft_len/2) / max(pd_raw_fft) + eps);
pd_lpf_fft_db = 20*log10(pd_lpf_fft(1:fft_len/2) / max(pd_lpf_fft) + eps);
```

转换为 dB 幅度，用于观察低通前后 `10 MHz` 分量的变化。

---

## 23. 时域图说明

第一张图包含四个子图。

### 23.1 输入信号和 NCO 输出

```matlab
plot(t*1e6, input_sig, 'b'); hold on;
plot(t*1e6, nco_sin, 'r--');
```

用于观察 NCO 输出是否逐渐跟上输入信号。

### 23.2 鉴相器原始输出和低通输出

```matlab
plot(t*1e6, pd_raw, ...); hold on;
plot(t*1e6, pd_lpf, ...);
```

`pd_raw` 中包含明显高频分量。

`pd_lpf` 是低通后的平滑控制量。

### 23.3 相位误差

```matlab
plot(t*1e6, phase_err * 180/pi, 'k');
```

单位从弧度转换为度：

$$
\theta_{\text{deg}}
=
\theta_{\text{rad}}\frac{180}{\pi}
$$

用于观察相位误差是否逐渐进入稳定状态。

### 23.4 NCO 瞬时频率

```matlab
plot(t*1e6, inst_freq/1e6);
```

单位从 Hz 转换为 MHz。

用于观察 NCO 是否从 `4.90 MHz` 被拉到 `5 MHz`。

---

## 24. 频谱图说明

```matlab
plot(freq_axis/1e6, pd_raw_fft_db, ...); hold on;
plot(freq_axis/1e6, pd_lpf_fft_db, ...);
```

这张图用来对比：

- `pd_raw` 的频谱
- `pd_lpf` 的频谱

重点看 `10 MHz` 附近。

如果低通滤波器有效，则 `pd_lpf` 中 `10 MHz` 分量应该明显低于 `pd_raw`。

---

## 25. 稳态结果统计

```matlab
lock_region = round(0.8*N):N;
steady_phase_err_deg = mean(phase_err(lock_region)) * 180/pi;
steady_freq_mhz = mean(inst_freq(lock_region)) / 1e6;
```

这里取最后 20% 的数据作为稳态区域。

估计锁定后的平均相位误差：

$$
\bar{\theta}_{e,\text{ss}}
=
\text{mean}(\theta_e)
$$

估计锁定后的平均 NCO 频率：

$$
\bar{f}_{\text{nco,ss}}
=
\text{mean}(f_{\text{inst}})
$$

当前脚本典型输出：

```text
Steady NCO freq     : 4.999990 MHz
Steady phase error  : 12.104 deg
```

说明 NCO 已经基本被拉到输入频率。

---

## 26. 保存图片

```matlab
saveas(fig_time, fullfile(figure_dir, 'first_order_pll_time_domain.png'));
saveas(fig_spectrum, fullfile(figure_dir, 'first_order_pll_pd_spectrum.png'));
```

脚本会把仿真图保存到：

```text
figures/
```

这样后续修改参数后，可以对比不同实验结果。

---

## 27. 第一版脚本中最值得改的参数

后续实验可以优先改这几个参数。

| 参数 | 建议实验 |
| --- | --- |
| `f_nco0` | 改成 `4.95e6`、`4.8e6`，观察捕获能力 |
| `loop_gain` | 改成 `0.03`、`0.08`、`0.2`，观察锁定速度和稳定性 |
| `lpf_fc` | 改成 `0.2e6`、`2e6`、`5e6`，观察 10 MHz 残留和环路响应 |
| `input_phase0` | 改成不同初始相位，观察相位捕获过程 |
| `sim_time` | 增加仿真时间，观察慢环路是否最终锁定 |

---

## 28. 这版仿真的意义

这份代码的核心意义是先把 PLL 的反馈过程看清楚：

1. 正弦鉴相器把相位差变成电压/数值误差。
2. 低通滤波器滤掉相乘产生的高频和频项。
3. NCO 根据误差信号改变自己的频率。
4. 反馈使 NCO 相位逐渐跟踪输入信号相位。
5. 一阶环在存在固定频偏时，会留下非零稳态相位误差。

后续可以在此基础上继续扩展：

- 加入噪声
- 加入更大的频偏
- 扫描环路增益
- 比较不同低通滤波器
- 改成二阶 PLL
- 改成定点 NCO
- 进入 Verilog/FPGA 实现
