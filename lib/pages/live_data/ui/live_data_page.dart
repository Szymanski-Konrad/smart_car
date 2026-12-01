import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/resources/pids.dart';
import 'package:smart_car_old/app/resources/strings.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/live_data/ui/all_pids_tab.dart';
import 'package:smart_car_old/pages/live_data/ui/bluetooth_logs_tab.dart';
import 'package:smart_car_old/pages/live_data/ui/charts_tab.dart';
import 'package:smart_car_old/pages/live_data/ui/live_trip_preview_tab.dart';
import 'package:smart_car_old/utils/route_argument.dart';

class LiveDataPageArguments {
  LiveDataPageArguments({this.isLocalMode = false});

  final bool isLocalMode;
}

class LiveDataPage extends StatelessWidget
    with RouteArgument<LiveDataPageArguments> {
  const LiveDataPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isLocalMode = getArgument(context).isLocalMode;
    return PopScope(
      canPop: true,

      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        if (isLocalMode || GlobalBlocs.liveData.state.isConnectingError) {
          GlobalBlocs.liveData.closeConnection();
        }
      },
      child: BlocBuilder<LiveDataCubit, LiveDataState>(
        bloc: GlobalBlocs.liveData,
        buildWhen: (p, n) =>
            p.isConnectingError != n.isConnectingError ||
            p.isConnecting != n.isConnecting ||
            p.isObdConnected != n.isObdConnected ||
            p.connectionError != n.connectionError ||
            p.isLocalMode != n.isLocalMode ||
            p.isRunning != n.isRunning ||
            p.isTripClosing != n.isTripClosing ||
            p.localTripProgress != n.localTripProgress ||
            p.supportedPids.length != n.supportedPids.length,
        builder: (context, state) {
          if (state.isConnectingError) {
            return Scaffold(
              appBar: AppBar(),
              body: const Center(child: Text(Strings.cannotConnect)),
            );
          }

          // Never present live data before the native socket is confirmed.
          final awaitingConnection = !isLocalMode && !state.isObdConnected;
          if (awaitingConnection) {
            return Scaffold(
              appBar: AppBar(title: const Text(Strings.connecting)),
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        state.isConnecting
                            ? Strings.connecting
                            : Strings.connectionRequired,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: GlobalBlocs.liveData.closeConnection,
                        child: const Text('Zakończ'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return Scaffold(
            appBar: AppBar(
              title: Text(
                state.isLocalMode
                    ? Strings.progress(state.localTripProgress)
                    : state.isConnecting
                    ? Strings.connecting
                    : Strings.connected,
              ),
              actions: [
                IconButton(
                  onPressed: GlobalBlocs.liveData.closeConnection,
                  icon: const Icon(Icons.save_alt),
                ),
                if (state.supportedPids.isNotEmpty)
                  IconButton(
                    onPressed: () => showSupportedCommandsDialog(
                      context,
                      state.supportedPids,
                      GlobalBlocs.liveData,
                      state,
                    ),
                    icon: const Icon(Icons.list),
                  ),
              ],
            ),

            body: SafeArea(
              child: DefaultTabController(
                length: 4,
                child: Column(
                  children: [
                    const TabBar(
                      isScrollable: false,
                      tabs: [
                        Tab(
                          icon: Icon(Icons.dashboard, size: 22),
                          text: 'Podsumowanie',
                        ),
                        Tab(
                          icon: Icon(Icons.show_chart, size: 22),
                          text: 'Wykresy',
                        ),
                        Tab(icon: Icon(Icons.list, size: 22), text: 'PIDs'),
                        Tab(icon: Icon(Icons.terminal, size: 22), text: 'Logi'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          const LiveTripPreviewTab(),
                          const ChartsTab(),
                          const AllPidsTab(),
                          const BluetoothLogsTab(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void showSupportedCommandsDialog(
    BuildContext context,
    List<String> pids,
    LiveDataCubit cubit,
    LiveDataState state,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              actions: [
                ElevatedButton(
                  onPressed:
                      cubit.state.isObdConnected || cubit.state.isLocalMode
                      ? () => cubit.listenAllPids(pids)
                      : null,
                  child: const Text('Send'),
                ),
              ],
              title: Text(
                Strings.supportedCommandsCount(
                  cubit.commands.length,
                  pids.length,
                ),
              ),
              content: SizedBox(
                height: MediaQuery.of(context).size.height * 0.6,
                width: MediaQuery.of(context).size.width * 0.5,
                child: ListView.builder(
                  itemCount: pids.length,
                  itemBuilder: (context, index) {
                    final pid = pids[index].substring(pids[index].length - 2);
                    final value = cubit.commands.any(
                      (command) => command.command == pids[index],
                    );
                    final isUntouchable = untouchableCommads.contains(pid);
                    return CheckboxListTile(
                      value: value,
                      onChanged:
                          !isUntouchable //&& state.isLocalMode
                          ? (value) {
                              if (value != null) {
                                cubit.editCommandList(value, pids[index]);
                                setState.call(() {});
                              }
                            }
                          : null,
                      title: Text(pid),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(left: 8.0),
                        child: Text(
                          pidsDescription[pid] ?? Strings.noDescription,
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }
}
