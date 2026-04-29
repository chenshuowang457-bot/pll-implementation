# 二阶 PLL MATLAB 代码详解

本文对应脚本：

`matlab/second_order_pll_sine_pd_demo.m`

这份脚本是在一阶 PLL 的基础上升级得到的。主要变化是：

> 把原来单纯的比例控制，升级成 PI 环路滤波器。

---

## 1. 从一阶环到二阶环

一阶环的 NCO 控制公式是：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
+
K_{\text{loop}}e[n]
$$

其中：

- $\omega_{\text{inst}}[n]$：NCO 当前瞬时相位增量
- $\omega_{\text{nco0}}$：NCO 自由振荡相位增量
- $e[n]$：低通后的鉴相误差
- $K_{\text{loop}}$：环路增益

一阶环的问题是：

> 如果 NCO 自由振荡频率和输入频率之间存在固定频偏，锁定后必须保留一个非零相位误差，用这个误差产生持续控制量。

二阶环把控制器换成 PI 结构：

$$
u[n]
=
K_p e[n] + K_i \sum_{m=0}^{n} e[m]
$$

NCO 更新公式变成：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}} + u[n]
$$

也就是：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
+
K_p e[n]
+
K_i \sum_{m=0}^{n} e[m]
$$

---

## 2. 二阶环为什么能消除固定频偏下的稳态误差

假设：

$$
f_{\text{in}} = 5\,\text{MHz}
$$

$$
f_{\text{nco0}} = 4.90\,\text{MHz}
$$

频偏为：

$$
\Delta f
=
100\,\text{kHz}
$$

对应的每拍相位增量差为：

$$
\Delta \omega
=
2\pi \frac{\Delta f}{f_s}
$$

代入：

$$
\Delta \omega
=
2\pi \frac{100\times 10^3}{50\times 10^6}
\approx
0.01257
\,\text{rad/sample}
$$

锁定后，NCO 必须满足：

$$
\omega_{\text{inst}}
=
\omega_{\text{in}}
$$

也就是：

$$
\omega_{\text{nco0}} + u_{\text{ss}}
=
\omega_{\text{in}}
$$

所以控制量稳态值应该是：

$$
u_{\text{ss}}
=
\omega_{\text{in}} - \omega_{\text{nco0}}
=
0.01257
$$

一阶环只能依靠当前误差 $e_{\text{ss}}$ 产生这个控制量。

二阶环则不同：积分器可以把过去的误差累加成一个常数控制量。锁定后即使当前误差很小，积分器仍然保留：

$$
\text{freq\_integrator}
\approx
0.01257
$$

所以二阶环可以在存在固定频偏时，把稳态相位误差压到接近 0。

---

## 3. 脚本的整体结构

代码中的二阶 PLL 可以理解为：

```text
输入正弦信号
    |
    v
正弦鉴相器
    |
    v
鉴相后低通滤波器
    |
    v
PI 环路滤波器
    |
    v
NCO 相位累加器
    |
    v
反馈本振
```

对应代码主线：

```matlab
pd_raw(k) = input_sig(k) * nco_cos(k);
pd_lpf(k) = lowpass(pd_raw(k));

prop_term(k) = Kp * pd_lpf(k);
freq_integrator(k) = freq_integrator(k-1) + Ki * pd_lpf(k);
control_word(k) = freq_integrator(k) + prop_term(k);

inst_w = w_nco0 + control_word(k);
nco_phase(k+1) = nco_phase(k) + inst_w;
```

---

## 4. 基本参数

```matlab
fs = 50e6;
fin = 5e6;
f_nco0 = 4.90e6;
```

含义：

| 参数 | 含义 |
| --- | --- |
| `fs` | 采样率，50 MHz |
| `fin` | 输入信号频率，5 MHz |
| `f_nco0` | NCO 自由振荡频率，4.90 MHz |

初始频偏：

$$
\Delta f
=
f_{\text{in}} - f_{\text{nco0}}
=
100\,\text{kHz}
$$

---

## 5. 仿真时间

```matlab
sim_time = 200e-6;
N = round(sim_time * fs);
n = 0:N-1;
t = n / fs;
```

仿真时间：

$$
T_{\text{sim}} = 200\,\mu s
$$

采样点数：

$$
N = T_{\text{sim}}f_s
=
200\times 10^{-6}
\times
50\times 10^6
=
10000
$$

二阶环中积分项需要一点时间收敛，所以仿真时间比一阶示例略长。

---

## 6. 鉴相后低通滤波器

```matlab
lpf_fc = 1.0e6;
alpha = 1 - exp(-2*pi*lpf_fc/fs);
```

正弦鉴相器输出为：

$$
\sin(\theta_i)\cos(\theta_o)
=
\frac{1}{2}\sin(\theta_i-\theta_o)
+
\frac{1}{2}\sin(\theta_i+\theta_o)
$$

当输入和 NCO 都在 5 MHz 附近时：

$$
f_i + f_o \approx 10\,\text{MHz}
$$

所以低通滤波器主要用于滤除 10 MHz 和频项。

低通公式：

$$
y[n]
=
y[n-1]
+
\alpha(x[n]-y[n-1])
$$

其中：

- $x[n]$ 是 `pd_raw`
- $y[n]$ 是 `pd_lpf`

---

## 7. PI 参数 `Kp` 和 `Ki`

```matlab
Kp = 0.06;
Ki = 2.0e-4;
```

### 7.1 `Kp` 的作用

比例支路：

$$
u_p[n] = K_p e[n]
$$

对应代码：

```matlab
prop_term(k) = Kp * pd_lpf(k);
```

作用：

- 当前误差一出现，立刻产生修正
- 增大 `Kp` 通常会加快响应
- `Kp` 过大可能导致振荡或频率抖动

### 7.2 `Ki` 的作用

积分支路：

$$
u_i[n]
=
u_i[n-1] + K_i e[n]
$$

对应代码：

```matlab
freq_integrator(k) = freq_integrator(k-1) + Ki * pd_lpf(k);
```

作用：

- 把长期存在的小误差累加起来
- 自动形成频偏补偿量
- 消除固定频偏造成的稳态相位误差
- `Ki` 过大可能导致超调或不稳定

---

## 8. 输入信号

```matlab
input_phase = 2*pi*fin*t + input_phase0;
input_sig = sin(input_phase);
```

输入相位：

$$
\theta_i[n]
=
2\pi f_{\text{in}}t[n]
+
\theta_{i0}
$$

输入信号：

$$
x[n]
=
\sin(\theta_i[n])
$$

当前：

$$
f_{\text{in}} = 5\,\text{MHz}
$$

$$
f_s = 50\,\text{MHz}
$$

所以每个采样点输入相位前进：

$$
2\pi\frac{5}{50}
=
0.2\pi
=
36^\circ
$$

---

## 9. NCO 自由振荡相位增量

```matlab
w_nco0 = 2*pi*f_nco0/fs;
w_in = 2*pi*fin/fs;
```

NCO 自由振荡步长：

$$
\omega_{\text{nco0}}
=
2\pi\frac{f_{\text{nco0}}}{f_s}
$$

输入信号步长：

$$
\omega_{\text{in}}
=
2\pi\frac{f_{\text{in}}}{f_s}
$$

二者差值：

$$
\omega_{\text{in}}-\omega_{\text{nco0}}
=
2\pi\frac{f_{\text{in}}-f_{\text{nco0}}}{f_s}
$$

在本例中：

$$
\omega_{\text{in}}-\omega_{\text{nco0}}
\approx
0.01257
\,\text{rad/sample}
$$

脚本中把这个值画成红色虚线，用来观察积分器最终是否收敛到正确补偿量。

---

## 10. 正弦鉴相器

```matlab
pd_raw(k) = input_sig(k) * nco_cos(k);
```

对应：

$$
pd_{\text{raw}}[n]
=
\sin(\theta_i[n])\cos(\theta_o[n])
$$

展开：

$$
pd_{\text{raw}}[n]
=
\frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
+
\frac{1}{2}\sin(\theta_i[n]+\theta_o[n])
$$

低通后近似：

$$
pd_{\text{lpf}}[n]
\approx
\frac{1}{2}\sin(\theta_e[n])
$$

其中：

$$
\theta_e[n]
=
\theta_i[n]-\theta_o[n]
$$

---

## 11. PI 环路滤波器

代码：

```matlab
prop_term(k) = Kp * pd_lpf(k);
freq_integrator(k) = freq_integrator(k-1) + Ki * pd_lpf(k);
control_word(k) = freq_integrator(k) + prop_term(k);
```

数学形式：

$$
u_p[n] = K_p e[n]
$$

$$
u_i[n] = u_i[n-1] + K_i e[n]
$$

$$
u[n] = u_p[n] + u_i[n]
$$

其中：

- $u_p[n]$ 是比例支路
- $u_i[n]$ 是积分支路
- $u[n]$ 是总控制量

在脚本里：

$$
e[n] = pd_{\text{lpf}}[n]
$$

---

## 12. NCO 更新

```matlab
inst_w = w_nco0 + control_word(k);
nco_phase(k+1) = nco_phase(k) + inst_w;
```

对应：

$$
\omega_{\text{inst}}[n]
=
\omega_{\text{nco0}}
+
u[n]
$$

$$
\theta_o[n+1]
=
\theta_o[n]
+
\omega_{\text{inst}}[n]
$$

这就是数字 NCO 的核心：  

> 控制每个采样点的相位增量，就控制了输出频率。

---

## 13. 稳态时应该看到什么

锁定后，NCO 频率应该接近：

$$
5\,\text{MHz}
$$

即：

```text
Steady NCO freq ≈ 5.000000 MHz
```

积分器输出应该接近：

$$
\omega_{\text{in}}-\omega_{\text{nco0}}
\approx
0.01257
\,\text{rad/sample}
$$

即：

```text
Steady integrator output ≈ 0.01257 rad/sample
```

相位误差应该接近：

$$
0^\circ
$$

这正是二阶环相对于一阶环最重要的变化。

---

## 14. 图像怎么看

脚本生成两张图。

### 14.1 时域图

文件：

`figures/second_order_pll_time_domain.png`

包含五个子图：

| 子图 | 观察内容 |
| --- | --- |
| 输入与 NCO 输出 | 看 NCO 波形是否跟上输入 |
| 鉴相器输出 | 看低通是否滤掉高频分量 |
| 相位误差 | 看误差是否收敛到 0 附近 |
| NCO 瞬时频率 | 看 NCO 是否从 4.90 MHz 拉到 5 MHz |
| PI 支路 | 看积分项是否收敛到所需频率补偿量 |

### 14.2 鉴相器频谱图

文件：

`figures/second_order_pll_pd_spectrum.png`

用于观察：

- `pd_raw` 中的 10 MHz 分量
- `pd_lpf` 中 10 MHz 分量是否被压低

---

## 15. 可以做的参数实验

### 15.1 改 `Kp`

例如：

```matlab
Kp = 0.03;
Kp = 0.10;
Kp = 0.20;
```

观察：

- 锁定速度
- 相位误差是否振荡
- NCO 频率是否抖动

### 15.2 改 `Ki`

例如：

```matlab
Ki = 5e-5;
Ki = 5e-4;
Ki = 1e-3;
```

观察：

- 积分项收敛快慢
- 稳态误差是否接近 0
- 是否出现超调或不稳定

### 15.3 改 `f_nco0`

例如：

```matlab
f_nco0 = 4.95e6;
f_nco0 = 4.80e6;
f_nco0 = 5.10e6;
```

观察：

- 不同初始频偏下能否锁定
- 积分器最终停在哪个值

### 15.4 改 `lpf_fc`

例如：

```matlab
lpf_fc = 0.2e6;
lpf_fc = 2.0e6;
lpf_fc = 5.0e6;
```

观察：

- 10 MHz 残留
- 环路响应速度
- 控制量抖动

---

## 16. 和一阶环的核心区别

一阶环：

$$
\omega_{\text{inst}}
=
\omega_{\text{nco0}}
+
K e
$$

固定频偏下，必须有非零 $e_{\text{ss}}$。

二阶环：

$$
\omega_{\text{inst}}
=
\omega_{\text{nco0}}
+
K_p e
+
K_i \sum e
$$

固定频偏由积分项承担，稳态时 $e_{\text{ss}}$ 可以接近 0。

一句话总结：

> 一阶环用“当前相位误差”持续拉频率；二阶环用“积分器记住的频率修正量”持续拉频率。

---

## 17. 后续学习方向

这份脚本跑通后，下一步可以继续做：

1. `Kp`、`Ki` 参数扫描实验。
2. 用环路带宽和阻尼系数设计 `Kp`、`Ki`。
3. 给输入信号加入相位噪声或频率阶跃。
4. 把 NCO 改成定点相位累加器。
5. 把 PI 环路滤波器改成定点实现。
6. 进入 Verilog/FPGA 实现。
