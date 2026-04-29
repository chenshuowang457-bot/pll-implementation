# 一阶 PLL 环路增益 `loop_gain` 设计说明

本文对应脚本：

`matlab/first_order_pll_sine_pd_demo.m`

讨论这行代码的设计含义：

```matlab
inst_w = w_nco0 + loop_gain * pd_lpf(k);
```

其中：

- `inst_w`：NCO 当前采样点的瞬时相位增量，单位是 `rad/sample`
- `w_nco0`：NCO 自由振荡频率对应的相位增量，单位是 `rad/sample`
- `pd_lpf(k)`：鉴相器输出经过低通滤波后的误差信号
- `loop_gain`：环路增益，把鉴相误差转换成 NCO 相位增量修正量

---

## 1. NCO 相位更新公式

在脚本中，NCO 的相位累加公式是：

$$
\theta_o[n+1]
= \theta_o[n] + \omega_{\text{inst}}[n]
$$

其中瞬时相位增量为：

$$
\omega_{\text{inst}}[n]
= \omega_{\text{nco0}} + K_{\text{loop}} e[n]
$$

对应 MATLAB 代码：

```matlab
inst_w = w_nco0 + loop_gain * pd_lpf(k);
nco_phase(k+1) = nco_phase(k) + inst_w;
```

这里：

$$
K_{\text{loop}} = \texttt{loop\_gain}
$$

$$
e[n] = \texttt{pd\_lpf(k)}
$$

所以 `loop_gain` 的作用是：

> 把低通后的鉴相误差信号转换成 NCO 的频率/相位增量修正量。

---

## 2. 频率和每拍相位增量的关系

一个频率为 $f$ 的离散正弦信号，每个采样点增加的相位为：

$$
\omega = 2\pi \frac{f}{f_s}
$$

其中：

- $f$ 是信号频率
- $f_s$ 是采样率
- $\omega$ 的单位是 `rad/sample`

脚本中的采样率为：

$$
f_s = 50\,\text{MHz}
$$

输入信号频率为：

$$
f_{\text{in}} = 5\,\text{MHz}
$$

NCO 初始频率为：

$$
f_{\text{nco0}} = 4.90\,\text{MHz}
$$

因此初始频偏为：

$$
\Delta f
= f_{\text{in}} - f_{\text{nco0}}
= 5\,\text{MHz} - 4.90\,\text{MHz}
= 100\,\text{kHz}
$$

把频偏换成每拍相位增量差：

$$
\Delta \omega
= 2\pi \frac{\Delta f}{f_s}
$$

代入数值：

$$
\Delta \omega
= 2\pi \frac{100\times 10^3}{50\times 10^6}
$$

$$
\Delta \omega
\approx 0.01257\,\text{rad/sample}
$$

这意味着：

> 如果 NCO 要从 `4.90 MHz` 被拉到 `5 MHz`，环路控制项最终需要提供大约  
> $0.01257\,\text{rad/sample}$ 的额外相位增量。

也就是：

$$
K_{\text{loop}} e_{\text{ss}}
\approx 0.01257
$$

其中 $e_{\text{ss}}$ 是锁定后的稳态鉴相误差。

---

## 3. 正弦鉴相器的输出

脚本中使用的鉴相器是：

```matlab
pd_raw(k) = input_sig(k) * nco_cos(k);
```

也就是：

$$
pd_{\text{raw}}[n]
= \sin(\theta_i[n])\cos(\theta_o[n])
$$

根据三角恒等式：

$$
\sin A \cos B
= \frac{1}{2}\sin(A-B) + \frac{1}{2}\sin(A+B)
$$

所以：

$$
pd_{\text{raw}}[n]
= \frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
+ \frac{1}{2}\sin(\theta_i[n]+\theta_o[n])
$$

其中：

$$
\frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
$$

是我们需要的低频相位误差信息。

而：

$$
\frac{1}{2}\sin(\theta_i[n]+\theta_o[n])
$$

是高频和频项。

当输入和 NCO 都在 $5\,\text{MHz}$ 附近时，和频项大约是：

$$
5\,\text{MHz} + 5\,\text{MHz} = 10\,\text{MHz}
$$

低通滤波器的作用就是滤掉这个 $10\,\text{MHz}$ 分量，留下近似的相位误差：

$$
e[n] = pd_{\text{lpf}}[n]
\approx \frac{1}{2}\sin(\theta_i[n]-\theta_o[n])
$$

令相位误差为：

$$
\theta_e[n] = \theta_i[n]-\theta_o[n]
$$

则有：

$$
e[n] \approx \frac{1}{2}\sin(\theta_e[n])
$$

---

## 4. 为什么 `loop_gain = 0.12` 会得到约 12 度稳态相位误差

脚本中：

```matlab
loop_gain = 0.12;
```

锁定后，NCO 要补偿的相位增量约为：

$$
\Delta \omega \approx 0.01257\,\text{rad/sample}
$$

所以稳态时需要满足：

$$
K_{\text{loop}} e_{\text{ss}}
\approx 0.01257
$$

代入：

$$
K_{\text{loop}} = 0.12
$$

得到：

$$
e_{\text{ss}}
\approx \frac{0.01257}{0.12}
$$

$$
e_{\text{ss}}
\approx 0.1047
$$

又因为正弦鉴相器低通后近似为：

$$
e_{\text{ss}}
\approx \frac{1}{2}\sin(\theta_{e,\text{ss}})
$$

所以：

$$
\frac{1}{2}\sin(\theta_{e,\text{ss}})
\approx 0.1047
$$

两边乘以 2：

$$
\sin(\theta_{e,\text{ss}})
\approx 0.2094
$$

因此：

$$
\theta_{e,\text{ss}}
\approx \arcsin(0.2094)
$$

$$
\theta_{e,\text{ss}}
\approx 12.1^\circ
$$

这和脚本运行结果一致：

```text
Steady phase error  : 12.104 deg
```

---

## 5. 反过来如何设计 `loop_gain`

如果希望 PLL 能补偿某个最大频偏 $\Delta f_{\max}$，并且希望锁定后的相位误差不要超过某个目标值 $\theta_{e,\max}$，可以先用下面的近似方法估算 `loop_gain`。

### 5.1 计算最大频偏对应的相位增量

$$
\Delta \omega_{\max}
= 2\pi \frac{\Delta f_{\max}}{f_s}
$$

### 5.2 计算允许的最大鉴相误差输出

对于当前正弦鉴相器：

$$
e_{\max}
\approx \frac{1}{2}\sin(\theta_{e,\max})
$$

### 5.3 估算环路增益

锁定时大致需要：

$$
K_{\text{loop}} e_{\max}
\ge \Delta \omega_{\max}
$$

因此：

$$
K_{\text{loop}}
\ge
\frac{\Delta \omega_{\max}}{e_{\max}}
$$

代入正弦鉴相器表达式：

$$
K_{\text{loop}}
\ge
\frac{
2\pi \frac{\Delta f_{\max}}{f_s}
}{
\frac{1}{2}\sin(\theta_{e,\max})
}
$$

---

## 6. 例子：希望补偿 100 kHz 频偏，稳态误差小于 20 度

设：

$$
\Delta f_{\max} = 100\,\text{kHz}
$$

$$
f_s = 50\,\text{MHz}
$$

$$
\theta_{e,\max} = 20^\circ
$$

先算频偏对应的相位增量：

$$
\Delta \omega_{\max}
= 2\pi \frac{100\times 10^3}{50\times 10^6}
$$

$$
\Delta \omega_{\max}
\approx 0.01257
$$

再算允许的鉴相误差输出：

$$
e_{\max}
= \frac{1}{2}\sin(20^\circ)
$$

$$
e_{\max}
\approx 0.171
$$

因此：

$$
K_{\text{loop}}
\ge
\frac{0.01257}{0.171}
$$

$$
K_{\text{loop}}
\ge 0.0735
$$

所以如果只从稳态频偏补偿角度看，`loop_gain` 至少应该在 `0.07` 左右。

脚本中取：

```matlab
loop_gain = 0.12;
```

这会让同样的 `100 kHz` 频偏对应更小的稳态相位误差：

$$
\theta_{e,\text{ss}} \approx 12.1^\circ
$$

---

## 7. `loop_gain` 过大或过小会怎样

### `loop_gain` 太小

如果 `loop_gain` 太小，则同样的鉴相误差只能产生很小的 NCO 修正量。

可能现象：

- 锁定速度慢
- 稳态相位误差变大
- 频偏较大时拉不住
- 可能出现持续滑相

### `loop_gain` 太大

如果 `loop_gain` 太大，则 NCO 对误差信号过于敏感。

可能现象：

- 锁定速度变快
- NCO 频率抖动增大
- 相位误差波形振荡
- 严重时环路不稳定或失锁

---

## 8. 这版模型里的简化

当前脚本中的 `loop_gain` 是一个合并参数。

更严格的锁相环模型通常会拆成：

$$
K_d
$$

鉴相器增益；

$$
F(z)
$$

环路滤波器；

$$
K_0
$$

NCO 或 VCO 增益。

完整环路可以写成：

$$
\text{鉴相器} \rightarrow K_d
\rightarrow F(z)
\rightarrow K_0
\rightarrow \text{NCO}
$$

而当前脚本里：

```matlab
inst_w = w_nco0 + loop_gain * pd_lpf(k);
```

相当于把其中一部分增益合并到了：

$$
K_{\text{loop}}
$$

也就是 `loop_gain`。

这对于第一个 MATLAB 浮点仿真是合适的，因为它让我们先看清楚：

- 鉴相器输出是什么
- 10 MHz 分量为什么需要滤除
- NCO 如何被误差信号拉动
- 一阶环为什么会有稳态相位误差

等后续进入二阶环、环路带宽、阻尼系数和 FPGA 定点化时，再把这些增益拆开会更清楚。
