% second_order_pll_sine_pd_demo.m
%
% 二阶数字锁相环（PLL）浮点仿真示例
% ------------------------------------------------------------
% 本脚本是在一阶 PLL 脚本 first_order_pll_sine_pd_demo.m 的基础上改来的。
%
% 一阶环的控制方式是：
%   inst_w = w_nco0 + loop_gain * pd_lpf
%
% 二阶环把环路滤波器升级为 PI 结构：
%   freq_integrator[n] = freq_integrator[n-1] + Ki * pd_lpf[n]
%   inst_w[n] = w_nco0 + freq_integrator[n] + Kp * pd_lpf[n]
%
% 其中：
%   Kp * pd_lpf[n] 是比例支路，主要影响响应速度和阻尼；
%   freq_integrator[n] 是积分支路，主要用于自动消除固定频偏；
%   inst_w[n] 是 NCO 当前采样点的相位增量，单位 rad/sample。
%
% 为什么二阶环能减小稳态相位误差？
%
%   在一阶环里，如果 NCO 自由振荡频率和输入频率不同，
%   必须依靠一个非零稳态相位误差产生持续控制量。
%
%   在二阶环里，积分器会不断累加很小的相位误差，
%   最终形成一个近似恒定的频率修正量。
%   锁定后，即使瞬时相位误差接近 0，积分器仍然保留这份频率修正量。
%
% 本例参数：
%   输入信号频率 fin = 5 MHz
%   采样率       fs  = 50 MHz
%   NCO 初始频率 f_nco0 = 4.90 MHz
%   初始频偏     100 kHz
%   鉴相器       正弦鉴相器 input_sin * nco_cos
%   鉴相低通     一阶 IIR 低通，用于滤除约 10 MHz 的和频项

clear; clc; close all;

%% 1. 基本参数设置
fs = 50e6;                  % 采样率：50 MHz
fin = 5e6;                  % 输入正弦信号频率：5 MHz
f_nco0 = 4.90e6;            % NCO 自由振荡频率：4.90 MHz

sim_time = 200e-6;          % 二阶环多看一段时间，便于观察积分项收敛
N = round(sim_time * fs);   % 总采样点数
n = 0:N-1;                  % 离散采样点序号
t = n / fs;                 % 每个采样点对应的时间，单位 s

input_phase0 = deg2rad(60); % 输入信号初始相位
nco_phase0 = 0;             % NCO 初始相位

%% 2. 环路参数设置
% 鉴相后低通截止频率。
%
% 正弦鉴相器会产生：
%   低频项：0.5*sin(theta_i - theta_o)
%   高频项：0.5*sin(theta_i + theta_o)
%
% 输入和 NCO 都在 5 MHz 附近时，高频和频项大约是 10 MHz。
% 这里仍然用 1 MHz 低通来滤除这个 10 MHz 分量。
lpf_fc = 1.0e6;

% 二阶环 PI 参数。
%
% Kp：比例增益。
%   误差一出现，比例支路会立刻给 NCO 一个修正。
%   Kp 越大，响应越快，但过大时可能引入振荡和频率抖动。
%
% Ki：积分增益。
%   积分支路会把误差逐步累加为频率修正量。
%   Ki 越大，消除频偏越快，但过大时容易超调或震荡。
%
% 当前参数是用于入门观察的保守值。
% 在 100 kHz 初始频偏下，它能让 NCO 锁到 5 MHz 附近，
% 并把稳态相位误差压到接近 0 度。
Kp = 0.06;
Ki = 2.0e-4;

%% 3. 产生输入信号
% 输入相位：
%   theta_i[n] = 2*pi*fin*t[n] + input_phase0
%
% 输入信号：
%   input_sig[n] = sin(theta_i[n])
input_phase = 2*pi*fin*t + input_phase0;
input_sig = sin(input_phase);

%% 4. 为环路内部变量分配空间
nco_phase = zeros(1, N);        % NCO 相位累加值
nco_sin = zeros(1, N);          % NCO 正弦输出，用于和输入波形对比
nco_cos = zeros(1, N);          % NCO 余弦输出，用于正弦鉴相

pd_raw = zeros(1, N);           % 鉴相器原始输出，含 10 MHz 和频项
pd_lpf = zeros(1, N);           % 鉴相器输出低通后的结果

freq_integrator = zeros(1, N);  % PI 滤波器的积分支路，也就是频率修正记忆
prop_term = zeros(1, N);        % PI 滤波器的比例支路
control_word = zeros(1, N);     % 总控制量：freq_integrator + prop_term

phase_err = zeros(1, N);        % 输入相位减 NCO 相位，包裹到 [-pi, pi]
inst_freq = zeros(1, N);        % NCO 瞬时频率，单位 Hz

nco_phase(1) = nco_phase0;

% NCO 自由振荡相位增量。
% 这是 NCO 不受控制时，每个采样点相位增加多少。
w_nco0 = 2*pi*f_nco0/fs;

% 输入信号每拍相位增量。
% 后面画图时用来对比 NCO 实际相位增量是否追上输入。
w_in = 2*pi*fin/fs;

%% 5. 鉴相后低通滤波器
% 一阶 IIR 低通：
%
%   y[n] = y[n-1] + alpha * (x[n] - y[n-1])
%
% 这里 x[n] 是 pd_raw，y[n] 是 pd_lpf。
%
% alpha 由低通截止频率近似换算得到：
%
%   alpha = 1 - exp(-2*pi*lpf_fc/fs)
alpha = 1 - exp(-2*pi*lpf_fc/fs);

%% 6. 主循环：逐点运行二阶 PLL
for k = 1:N-1
    % 6.1 由当前 NCO 相位产生本振。
    nco_sin(k) = sin(nco_phase(k));
    nco_cos(k) = cos(nco_phase(k));

    % 6.2 正弦鉴相器。
    %
    %   sin(theta_i) * cos(theta_o)
    % = 0.5*sin(theta_i - theta_o)
    % + 0.5*sin(theta_i + theta_o)
    %
    % 第一项是相位误差项，第二项是约 10 MHz 的和频项。
    pd_raw(k) = input_sig(k) * nco_cos(k);

    % 6.3 低通滤波，滤除约 10 MHz 的和频项。
    if k == 1
        pd_lpf(k) = alpha * pd_raw(k);
    else
        pd_lpf(k) = pd_lpf(k-1) + alpha * (pd_raw(k) - pd_lpf(k-1));
    end

    % 6.4 PI 环路滤波器：比例支路。
    %
    % 比例支路对当前误差立即作出反应。
    % 它可以提高环路响应速度，但不能单独消除固定频偏下的稳态误差。
    prop_term(k) = Kp * pd_lpf(k);

    % 6.5 PI 环路滤波器：积分支路。
    %
    % 积分器把历史误差累加起来，形成一个频率修正量。
    %
    % 如果 NCO 长期偏慢，误差会让积分器逐渐增大；
    % 如果 NCO 长期偏快，误差会让积分器逐渐减小。
    %
    % 锁定后，freq_integrator 会停在一个近似常数。
    % 这个常数大约等于输入频率和 NCO 自由振荡频率之间的相位增量差：
    %
    %   2*pi*(fin - f_nco0)/fs
    %
    % 对本例来说约为 0.01257 rad/sample。
    if k == 1
        freq_integrator(k) = Ki * pd_lpf(k);
    else
        freq_integrator(k) = freq_integrator(k-1) + Ki * pd_lpf(k);
    end

    % 6.6 总控制量。
    %
    % 比例支路负责“现在就纠正”；
    % 积分支路负责“长期记住需要补多少频偏”。
    control_word(k) = freq_integrator(k) + prop_term(k);

    % 6.7 NCO 当前相位增量。
    %
    % w_nco0 是 NCO 自由振荡步长；
    % control_word 是环路给它加上的修正步长。
    inst_w = w_nco0 + control_word(k);

    % 6.8 NCO 相位累加。
    %
    % 后续 FPGA 实现时，这里对应相位累加器：
    %
    %   phase_acc <= phase_acc + freq_word + correction_word;
    nco_phase(k+1) = nco_phase(k) + inst_w;

    % 6.9 保存 NCO 瞬时频率。
    inst_freq(k) = inst_w * fs / (2*pi);

    % 6.10 计算真实相位误差，仅用于观察画图。
    phase_err(k) = mod(input_phase(k) - nco_phase(k) + pi, 2*pi) - pi;
end

%% 7. 补算最后一个采样点
nco_sin(N) = sin(nco_phase(N));
nco_cos(N) = cos(nco_phase(N));
pd_raw(N) = input_sig(N) * nco_cos(N);
pd_lpf(N) = pd_lpf(N-1) + alpha * (pd_raw(N) - pd_lpf(N-1));
prop_term(N) = Kp * pd_lpf(N);
freq_integrator(N) = freq_integrator(N-1) + Ki * pd_lpf(N);
control_word(N) = freq_integrator(N) + prop_term(N);
inst_freq(N) = (w_nco0 + control_word(N)) * fs / (2*pi);
phase_err(N) = mod(input_phase(N) - nco_phase(N) + pi, 2*pi) - pi;

%% 8. 频谱分析：观察鉴相器低通前后的频率分量
fft_len = 2^nextpow2(N);
freq_axis = (0:fft_len/2-1) * fs / fft_len;

% 手写 Hann 窗，避免依赖 Signal Processing Toolbox。
win = 0.5 - 0.5*cos(2*pi*(0:N-1)/(N-1));

pd_raw_fft = abs(fft(pd_raw .* win, fft_len));
pd_lpf_fft = abs(fft(pd_lpf .* win, fft_len));
pd_raw_fft_db = 20*log10(pd_raw_fft(1:fft_len/2) / max(pd_raw_fft) + eps);
pd_lpf_fft_db = 20*log10(pd_lpf_fft(1:fft_len/2) / max(pd_lpf_fft) + eps);

%% 9. 结果绘图
script_dir = fileparts(mfilename('fullpath'));
figure_dir = fullfile(script_dir, '..', 'figures');
if ~exist(figure_dir, 'dir')
    mkdir(figure_dir);
end

fig_time = figure('Name', 'Second Order PLL - Time Domain', 'Color', 'w');

subplot(5,1,1);
plot(t*1e6, input_sig, 'b'); hold on;
plot(t*1e6, nco_sin, 'r--');
grid on;
xlim([0, 5]);
ylabel('Amp');
title('Input signal and NCO output');
legend('input sin', 'NCO sin');

subplot(5,1,2);
plot(t*1e6, pd_raw, 'Color', [0.55 0.55 0.55]); hold on;
plot(t*1e6, pd_lpf, 'm', 'LineWidth', 1.1);
grid on;
xlim([0, 30]);
ylabel('PD');
title('Raw phase detector output and low-pass result');
legend('raw', 'LPF');

subplot(5,1,3);
plot(t*1e6, phase_err * 180/pi, 'k');
grid on;
ylabel('deg');
title('Wrapped phase error');

subplot(5,1,4);
plot(t*1e6, inst_freq/1e6, 'LineWidth', 1.1); hold on;
yline(fin/1e6, 'r--');
grid on;
ylabel('MHz');
title('NCO instantaneous frequency');
legend('NCO freq', 'input freq');

subplot(5,1,5);
plot(t*1e6, freq_integrator, 'b', 'LineWidth', 1.1); hold on;
plot(t*1e6, prop_term, 'Color', [0.85 0.33 0.10]);
yline(w_in - w_nco0, 'r--');
grid on;
xlabel('Time (\mus)');
ylabel('rad/sample');
title('PI loop filter terms');
legend('integrator', 'proportional', 'needed freq correction');

fig_spectrum = figure('Name', 'Second Order PLL - Phase Detector Spectrum', 'Color', 'w');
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
lock_region = round(0.8*N):N;
steady_phase_err_deg = mean(phase_err(lock_region)) * 180/pi;
steady_freq_mhz = mean(inst_freq(lock_region)) / 1e6;
steady_integrator = mean(freq_integrator(lock_region));
needed_correction = w_in - w_nco0;

fprintf('Sampling rate              : %.2f MHz\n', fs/1e6);
fprintf('Input frequency            : %.2f MHz\n', fin/1e6);
fprintf('Initial NCO freq           : %.2f MHz\n', f_nco0/1e6);
fprintf('LPF cutoff                 : %.2f MHz\n', lpf_fc/1e6);
fprintf('Kp                         : %.6f\n', Kp);
fprintf('Ki                         : %.6f\n', Ki);
fprintf('Needed freq correction     : %.8f rad/sample\n', needed_correction);
fprintf('Steady integrator output   : %.8f rad/sample\n', steady_integrator);
fprintf('Steady NCO freq            : %.6f MHz\n', steady_freq_mhz);
fprintf('Steady phase error         : %.4f deg\n', steady_phase_err_deg);

saveas(fig_time, fullfile(figure_dir, 'second_order_pll_time_domain.png'));
saveas(fig_spectrum, fullfile(figure_dir, 'second_order_pll_pd_spectrum.png'));
