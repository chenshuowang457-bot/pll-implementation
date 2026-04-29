% first_order_pll_sine_pd_demo.m
%
% 一阶锁相环（PLL）浮点仿真示例
% ------------------------------------------------------------
% 本脚本用于先把最基本的一阶锁相环跑通。它不是 FPGA 定点版，
% 而是“理论验证版 / MATLAB 参考模型”。
%
% 本例参数：
%   输入信号频率 fin = 5 MHz
%   采样率       fs  = 50 MHz
%   鉴相器       正弦鉴相器
%   低通滤波器   一阶 IIR 低通，用于滤除鉴相器输出中的 10 MHz 分量
%
% 一阶 PLL 的基本结构可以理解为：
%
%   输入正弦信号 x[n]
%          |
%          v
%   鉴相器：x[n] 与 NCO 正交本振相乘
%          |
%          v
%   环路低通滤波器：滤除高频和频项，只保留相位误差信息
%          |
%          v
%   NCO 相位累加器：根据误差信号调整输出相位/频率
%          |
%          v
%   NCO 输出反馈到鉴相器
%
% 为什么这里用 input_sin * nco_cos 作为正弦鉴相器？
%
%   设输入信号为：
%       x[n] = sin(theta_i[n])
%
%   NCO 产生正交本振：
%       cos(theta_o[n])
%
%   两者相乘：
%       sin(theta_i) * cos(theta_o)
%     = 0.5*sin(theta_i - theta_o) + 0.5*sin(theta_i + theta_o)
%
%   其中：
%       0.5*sin(theta_i - theta_o) 是我们想要的相位误差信息；
%       0.5*sin(theta_i + theta_o) 是和频项。
%
%   当输入和 NCO 都在 5 MHz 附近时，和频项大约在 10 MHz。
%   所以低通滤波器的主要任务就是压掉这个 10 MHz 分量。
%
% 一阶 PLL 的特点：
%   如果 NCO 自由振荡频率和输入频率存在固定频偏，
%   一阶环锁定后通常会保留一个非零稳态相位误差。
%   这个相位误差会产生一个直流控制量，用来把 NCO 拉到输入频率。

clear; clc; close all;

%% 1. 基本参数设置
% fs 是采样率。这里 50 MHz 表示每秒采样 5000 万次。
% 对 5 MHz 输入信号来说，每个周期有 10 个采样点。
fs = 50e6;

% fin 是输入信号频率。本实验输入一个 5 MHz 的正弦信号。
fin = 5e6;

% f_nco0 是 NCO 的自由振荡频率，也就是没有环路控制时的频率。
% 这里故意设置为 4.90 MHz，而不是 5 MHz。
% 这样可以观察 PLL 如何从 100 kHz 频偏中逐渐拉入锁定。
%
% 如果把它改成 5e6，主要看到的是相位锁定过程；
% 如果把它改得离 5 MHz 更远，可能锁定时间变长，甚至失锁。
f_nco0 = 4.99e6;

% sim_time 是仿真总时长。
% 120 us 在当前参数下足够观察一阶环从频偏到锁定的过程。
sim_time = 120e-6;

% N 是总采样点数。
% n 是离散时间序号：0, 1, 2, ...
% t 是对应的真实时间，单位是秒。
N = round(sim_time * fs);
n = 0:N-1;
t = n / fs;

% 输入信号初始相位。
% 这里设置成 60 度，只是为了让输入和 NCO 一开始有明显相位差。
input_phase0 = deg2rad(60);

% NCO 初始相位。
nco_phase0 = 0;

%% 2. 环路参数设置
% lpf_fc 是鉴相器后低通滤波器的截止频率。
%
% 鉴相器输出包含两部分：
%   1. 低频相位误差项：0.5*sin(theta_i - theta_o)
%   2. 高频和频项：    0.5*sin(theta_i + theta_o)
%
% 当输入约为 5 MHz、NCO 也约为 5 MHz 时，和频项约为 10 MHz。
% 因此这里设置 1 MHz 截止频率，目的是明显压制 10 MHz 分量。
%
% 注意：
%   低通截止频率不是越低越好。
%   截止频率太低，环路反应会慢；
%   截止频率太高，10 MHz 残留会更多，NCO 控制量会抖动。
lpf_fc = 1.0e6;

% loop_gain 是环路增益。
% 在这个离散模型里，它把低通后的鉴相误差转换成 NCO 相位增量修正量。
%
% NCO 更新公式是：
%   theta_o[n+1] = theta_o[n] + w_nco0 + loop_gain * pd_lpf[n]
%
% 其中：
%   theta_o[n] 是 NCO 当前相位；
%   w_nco0 是 NCO 自由振荡频率对应的每拍相位增量；
%   pd_lpf[n] 是滤波后的鉴相误差信号。
%
% loop_gain 越大，锁定越快，但过大可能振荡或不稳定。
% loop_gain 越小，锁定更平滑，但速度变慢，频偏大时可能拉不住。
loop_gain = 0.12;

%% 3. 产生输入信号
% 连续时间正弦在离散仿真中写成：
%   input_phase[n] = 2*pi*fin*t[n] + input_phase0
%   input_sig[n]   = sin(input_phase[n])
%
% input_phase 是输入信号的“真实相位轨迹”。
% 后面会用它和 NCO 相位相减，得到实际相位误差。
input_phase = 2*pi*fin*t + input_phase0;
input_sig = sin(input_phase);

%% 4. 为各个环路信号分配存储空间
% nco_phase：NCO 的相位累加值，单位 rad。
% nco_sin  ：NCO 输出的正弦本振，用来和输入波形对比。
% nco_cos  ：NCO 输出的余弦本振，用于正弦鉴相器。
%
% pd_raw   ：鉴相器直接相乘后的原始输出，里面含有 10 MHz 和频项。
% pd_lpf   ：pd_raw 经过低通滤波后的输出，近似相位误差信号。
%
% phase_err：输入相位减去 NCO 相位，并包裹到 [-pi, pi]。
% inst_freq：NCO 的瞬时频率，方便观察它是否被拉到 5 MHz。
nco_phase = zeros(1, N);
nco_sin = zeros(1, N);
nco_cos = zeros(1, N);
pd_raw = zeros(1, N);
pd_lpf = zeros(1, N);
phase_err = zeros(1, N);
inst_freq = zeros(1, N);

% 设置 NCO 初始相位。
nco_phase(1) = nco_phase0;

% 把 NCO 自由振荡频率 f_nco0 转成“每个采样周期增加多少相位”。
%
% 连续角频率：
%   omega = 2*pi*f
%
% 离散每拍相位增量：
%   w = omega / fs = 2*pi*f/fs
%
% 例如 f = 5 MHz、fs = 50 MHz 时：
%   w = 2*pi*5/50 = 0.2*pi rad/sample
w_nco0 = 2*pi*f_nco0/fs;

%% 5. 设计一阶 IIR 低通滤波器
% 这里使用一个非常简单的一阶低通：
%
%   y[n] = y[n-1] + alpha * (x[n] - y[n-1])
%
% 它可以理解为数字形式的 RC 低通。
%
% 当 alpha 较小：
%   y[n] 更新很慢，滤波更强，响应更慢。
%
% 当 alpha 较大：
%   y[n] 更快跟随 x[n]，滤波更弱，响应更快。
%
% 下面这个 alpha 由模拟 RC 低通的指数响应近似得到：
%   alpha = 1 - exp(-2*pi*fc/fs)
%
% 这里 fc = 1 MHz，fs = 50 MHz。
alpha = 1 - exp(-2*pi*lpf_fc/fs);

%% 6. 主循环：逐点运行 PLL
% PLL 是一个反馈系统。
% 当前时刻 NCO 的相位会影响鉴相器输出；
% 鉴相器输出经过低通后又会影响下一时刻 NCO 的相位。
%
% 所以这里不能完全用向量一次算完，而是用 for 循环逐点迭代。
for k = 1:N-1
    % 6.1 根据当前 NCO 相位生成本振信号。
    %
    % nco_sin 用于观察 NCO 输出是否跟上输入正弦；
    % nco_cos 用于鉴相。
    nco_sin(k) = sin(nco_phase(k));
    nco_cos(k) = cos(nco_phase(k));

    % 6.2 正弦鉴相器。
    %
    % 原始鉴相输出：
    %   pd_raw = sin(theta_i) * cos(theta_o)
    %
    % 展开后：
    %   pd_raw = 0.5*sin(theta_i - theta_o)
    %          + 0.5*sin(theta_i + theta_o)
    %
    % 第一项是慢变化的相位误差；
    % 第二项是约 10 MHz 的高频分量。
    pd_raw(k) = input_sig(k) * nco_cos(k);

    % 6.3 鉴相输出低通滤波。
    %
    % 低通滤波器的作用是滤掉约 10 MHz 的和频项，
    % 尽量留下 0.5*sin(theta_i - theta_o)。
    %
    % 当相位误差较小时：
    %   sin(theta_i - theta_o) ≈ theta_i - theta_o
    %
    % 因此锁定附近的 pd_lpf 可以近似看作线性相位误差。
    if k == 1
        pd_lpf(k) = alpha * pd_raw(k);
    else
        pd_lpf(k) = pd_lpf(k-1) + alpha * (pd_raw(k) - pd_lpf(k-1));
    end

    % 6.4 用滤波后的误差信号控制 NCO。
    %
    % 如果 NCO 频率偏低：
    %   输入相位会逐渐跑到 NCO 前面；
    %   鉴相器输出经过低通后形成正的控制量；
    %   NCO 相位增量变大，频率被拉高。
    %
    % 如果 NCO 频率偏高：
    %   控制量会朝相反方向变化；
    %   NCO 相位增量减小，频率被拉低。
    %
    % 这就是 PLL 负反馈的核心。
    inst_w = w_nco0 + loop_gain * pd_lpf(k);

    % 6.5 NCO 相位累加。
    %
    % NCO 本质上就是一个相位累加器：
    %   theta_o[n+1] = theta_o[n] + inst_w[n]
    %
    % 后续做 FPGA 时，这一步会对应相位累加器。
    nco_phase(k+1) = nco_phase(k) + inst_w;

    % 6.6 把当前相位增量换算成瞬时频率，单位 Hz。
    %
    % 因为：
    %   inst_w = 2*pi*f/fs
    % 所以：
    %   f = inst_w*fs/(2*pi)
    inst_freq(k) = inst_w * fs / (2*pi);

    % 6.7 计算实际相位误差。
    %
    % 这里不是环路内部必须的量，只是为了画图观察。
    %
    % 由于相位可以无限累加，直接相减会越来越大；
    % 所以用 mod 把相位误差包裹到 [-pi, pi]。
    %
    % 这等价于 MATLAB Mapping Toolbox 里的 wrapToPi，
    % 但这里手写，避免依赖额外工具箱。
    phase_err(k) = mod(input_phase(k) - nco_phase(k) + pi, 2*pi) - pi;
end

%% 7. 补算最后一个采样点
% 主循环运行到 N-1，是因为循环内部要写 nco_phase(k+1)。
% 这里把第 N 个点对应的输出量补齐，方便后面画图长度一致。
nco_sin(N) = sin(nco_phase(N));
nco_cos(N) = cos(nco_phase(N));
pd_raw(N) = input_sig(N) * nco_cos(N);
pd_lpf(N) = pd_lpf(N-1) + alpha * (pd_raw(N) - pd_lpf(N-1));
inst_freq(N) = (w_nco0 + loop_gain * pd_lpf(N)) * fs / (2*pi);
phase_err(N) = mod(input_phase(N) - nco_phase(N) + pi, 2*pi) - pi;

%% 8. 频谱分析：验证 10 MHz 分量是否被滤除
% 时域图能看到 pd_raw 很“抖”，pd_lpf 更平滑；
% 频谱图能更直接看到低通前后的频率成分变化。
%
% 这里重点观察：
%   pd_raw 中是否有明显的约 10 MHz 分量；
%   pd_lpf 中 10 MHz 分量是否被压低。
%
% 使用 Hann 窗是为了减小频谱泄漏。
% 这里手写 Hann 窗公式，避免依赖 Signal Processing Toolbox。
fft_len = 2^nextpow2(N);
freq_axis = (0:fft_len/2-1) * fs / fft_len;
win = 0.5 - 0.5*cos(2*pi*(0:N-1)/(N-1));

pd_raw_fft = abs(fft(pd_raw .* win, fft_len));
pd_lpf_fft = abs(fft(pd_lpf .* win, fft_len));

% 归一化到各自最大值，并转成 dB，便于观察相对幅度。
pd_raw_fft_db = 20*log10(pd_raw_fft(1:fft_len/2) / max(pd_raw_fft) + eps);
pd_lpf_fft_db = 20*log10(pd_lpf_fft(1:fft_len/2) / max(pd_lpf_fft) + eps);

%% 9. 绘图并保存结果
% 图 1：时域过程
%   第 1 幅：输入正弦和 NCO 正弦输出
%   第 2 幅：鉴相器原始输出和低通后输出
%   第 3 幅：输入相位与 NCO 相位之间的误差
%   第 4 幅：NCO 瞬时频率，观察是否拉到 5 MHz
%
% 图 2：鉴相器输出频谱
%   对比低通前后 10 MHz 分量的变化。
script_dir = fileparts(mfilename('fullpath'));
figure_dir = fullfile(script_dir, '..', 'figures');
if ~exist(figure_dir, 'dir')
    mkdir(figure_dir);
end

fig_time = figure('Name', 'First Order PLL - Time Domain', 'Color', 'w');

subplot(4,1,1);
plot(t*1e6, input_sig, 'b'); hold on;
plot(t*1e6, nco_sin, 'r--');
grid on;
xlim([0, 5]);
ylabel('Amplitude');
title('Input signal and NCO output');
legend('input sin', 'NCO sin');

subplot(4,1,2);
plot(t*1e6, pd_raw, 'Color', [0.55 0.55 0.55]); hold on;
plot(t*1e6, pd_lpf, 'm', 'LineWidth', 1.1);
grid on;
xlim([0, 20]);
ylabel('PD output');
title('Raw phase detector output and low-pass result');
legend('raw', 'LPF');

subplot(4,1,3);
plot(t*1e6, phase_err * 180/pi, 'k');
grid on;
ylabel('deg');
title('Wrapped phase error');

subplot(4,1,4);
plot(t*1e6, inst_freq/1e6, 'LineWidth', 1.1);
grid on;
xlabel('Time (\mus)');
ylabel('MHz');
title('NCO instantaneous frequency');

fig_spectrum = figure('Name', 'Phase Detector Spectrum', 'Color', 'w');
plot(freq_axis/1e6, pd_raw_fft_db, 'Color', [0.55 0.55 0.55]); hold on;
plot(freq_axis/1e6, pd_lpf_fft_db, 'm', 'LineWidth', 1.1);
grid on;
xlim([0, 20]);
ylim([-100, 5]);
xlabel('Frequency (MHz)');
ylabel('Magnitude (dB)');
title('Phase detector output spectrum before/after LPF');
legend('raw PD', 'LPF output');

%% 10. 打印关键结果
% 取最后 20% 的仿真数据作为“稳态区域”。
% 这里简单求平均，用来估计锁定后的 NCO 频率和相位误差。
%
% 注意：
%   如果环路没有锁定，这些平均值就没有稳态意义；
%   此时应该先看时域图，判断是否振荡、发散或周期滑移。
lock_region = round(0.8*N):N;
steady_phase_err_deg = mean(phase_err(lock_region)) * 180/pi;
steady_freq_mhz = mean(inst_freq(lock_region)) / 1e6;

fprintf('Sampling rate       : %.2f MHz\n', fs/1e6);
fprintf('Input frequency     : %.2f MHz\n', fin/1e6);
fprintf('Initial NCO freq    : %.2f MHz\n', f_nco0/1e6);
fprintf('LPF cutoff          : %.2f MHz\n', lpf_fc/1e6);
fprintf('Loop gain           : %.4f rad/sample\n', loop_gain);
fprintf('Steady NCO freq     : %.6f MHz\n', steady_freq_mhz);
fprintf('Steady phase error  : %.3f deg\n', steady_phase_err_deg);

% 保存图片，便于后面改参数后对比。
saveas(fig_time, fullfile(figure_dir, 'first_order_pll_time_domain.png'));
saveas(fig_spectrum, fullfile(figure_dir, 'first_order_pll_pd_spectrum.png'));
