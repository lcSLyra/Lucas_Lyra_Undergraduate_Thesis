# Electronic Fuel Injection for a Honda GX160 — Custom ECU

An electrical engineering capstone project that converts a carbureted, single-cylinder Honda GX160 engine to electronic fuel injection (EFI). The work combines mechanical retrofit, automotive electronics, embedded control and model-based verification.

The project first demonstrated sustained engine operation using Speeduino, then developed a custom STM32-based engine control unit (ECU) as an alternative controller.

**Polytechnic School, University of São Paulo (POLI-USP) · Electrical Engineering · 2026**

![Complete Honda GX160 experimental test bench](Experimental%20Test%20Bench/Bancada_Experimental_Final.png)

*Experimental test bench built around the Honda EP2500CX generator engine.*

## Project overview

The objective was to replace the mechanical carburetor with an electronically controlled injector while retaining the original magneto ignition. The fueling strategy is open-loop **Alpha-N**: engine speed (RPM) and throttle position (TPS) determine the injection pulse width through a calibrated fuel map.

| Component | Implementation |
| --- | --- |
| Engine | Honda GX160, single-cylinder, four-stroke, 163 cm³ |
| Engine speed sensor | SS41F Hall-effect sensor; one reference pulse per crankshaft revolution |
| Throttle position sensor | Delphi ICD00123-13B2 |
| Fuel injector | Magneti Marelli IWP065 |
| Fuel supply | Electric pump, 3.0 bar pressure regulation and return line |
| Initial controller | Speeduino v0.4.3d / Arduino Mega 2560 |
| Custom controller | WeAct Studio STM32G431CBU6 and custom interface PCB |
| Control strategy | Alpha-N, without oxygen-sensor feedback |

## Mechanical and electrical integration

I designed a throttle body in FreeCAD to accommodate the injector and TPS, produced a 3D-printed prototype, and installed it on the original engine intake. The test bench integrates the fuel supply, independent fused electrical branches, crankshaft sensing and injection control.

| Throttle body CAD | Assembled throttle body |
| --- | --- |
| ![Throttle body CAD model](Experimental%20Test%20Bench/Modelagem_borboleta.png) | ![Assembled prototype](Experimental%20Test%20Bench/TBI%20montada.png) |

![Electromechanical architecture](Diagrama%20eletromec%C3%A2nico.png)

*Electromechanical system diagram.*

The original [FreeCAD model](Experimental%20Test%20Bench/FinalTBI.FCStd) and [STL file](Experimental%20Test%20Bench/TBI-Body_Lyra-2.stl) are included.

## Stage 1 — Proof of concept with Speeduino

I assembled and configured Speeduino v0.4.3d with an Arduino Mega 2560 and TunerStudio. The Basic Distributor decoder was configured for two virtual cylinders to account for two reference pulses per 720° four-stroke cycle, while the actual engine retained a single injector.

TPS calibration, fuel-map adjustment and cranking enrichment were used to establish an initial operating calibration. **The engine started and sustained operation under open-loop electronic fuel injection.** This demonstrated the feasibility of the retrofit before substituting the custom ECU.

## Stage 2 — STM32-based ECU

I designed a dedicated interface PCB in KiCad and implemented the fuel-control logic using MATLAB/Simulink, STM32CubeMX and embedded C.

The architecture includes:

- TPS signal conditioning and analog acquisition;
- Hall-sensor input and timer-based engine-speed measurement;
- A 6 × 7 Alpha-N calibration map with interpolation and injector opening-time compensation;
- Timer-based injection pulse generation and a MOSFET power stage;
- Software logic for injection inhibition when relevant input faults are detected.

| PCB layout | 3D PCB model |
| --- | --- |
| ![KiCad PCB layout](PCB/Layout.png) | ![KiCad PCB 3D view](PCB/Circuito%203D.png) |

The editable [schematic](PCB/ECU.kicad_sch), [PCB layout](PCB/ECU.kicad_pcb) and [schematic PDF](PCB/ECU.pdf) are provided for review.

## Model-based design and verification

The application was developed in Simulink, with a separate Model-in-the-Loop (MIL) model for exercising control logic under synthetic inputs. The archived [MIL summary](Firmware/Results/resumo_mil.csv) reports **14 test scenarios and 161 passing checks**, with no recorded failures or errors. This is simulation evidence, not hardware-in-the-loop or engine validation.

![Alpha-N calibration surface](Firmware/Results/15_mapa_alpha_n.png)

*Archived Alpha-N calibration map.*

| Nominal operating scenario | TPS fault and loss of Hall signal |
| --- | --- |
| ![Nominal MIL test](Firmware/Results/01_nominal.png) | ![Fault response MIL test](Firmware/Results/03_tps_falha_hall.png) |

Other recorded tests cover TPS and RPM sweeps, interpolation, overspeed, timer overflow, capture overrun, ADC status and pulse-width limits. The [Results](Firmware/Results/) directory contains plots, CSV data and MATLAB artifacts.

## Results and limitations

| Milestone | Result |
| --- | --- |
| EFI mechanical and electrical retrofit | Assembled and tested |
| Engine operation with Speeduino | Demonstrated |
| Custom ECU schematic, PCB and prototype | Developed |
| Alpha-N control and fault-handling logic | Evaluated in MIL simulation |
| STM32 firmware | Flashed to the microcontroller |
| Engine start with the custom ECU | Not achieved |

During the second stage, the injector power stage did not operate as required. Insufficient supply voltage for the installed gate driver was investigated as a possible cause, but the root cause was not conclusively established. Further electrical measurements and hardware integration tests are needed.

The project therefore demonstrates a successful EFI conversion using Speeduino and the design and simulation verification of a custom ECU; it does not claim successful engine operation with the STM32 prototype.

## Repository contents

| Path | Contents |
| --- | --- |
| [Experimental Test Bench](Experimental%20Test%20Bench/) | Mechanical CAD, prototype and bench photographs |
| [PCB](PCB/) | KiCad source, schematic PDF and layout views |
| [Firmware](Firmware/) | Simulink models, MATLAB scripts, STM32 configuration and embedded C |
| [MIL results](Firmware/Results/) | Simulation plots, test summaries and calibration data |
| [Undergraduate thesis](Lucas_Soares_De_Lyra_Monografia_TCC.pdf) | Full technical monograph (Portuguese) |

The [MIL model](Firmware/GX160_ECU_MIL.slx), [MIL test script](Firmware/teste_mil_ecu.m), [extended test script](Firmware/teste_mil_ecu_ampliado.m), [hardware-targeted model](Firmware/GX160_ECU_STM32.slx) and [STM32CubeMX configuration](Firmware/GX160_ECU_STM32.ioc) are available for technical review. This is an academic prototype, not a production ECU or a validated installation guide.

## Author

**Lucas Soares de Lyra** — Electrical Engineering, POLI-USP.
