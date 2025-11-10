import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class SelectGymScreen extends StatelessWidget {
  SelectGymScreen({super.key});

  final gyms = [
    {'name': 'Planet Fitness', 'loc': LatLng(38.035, -78.50)},
    {'name': 'LA Fitness', 'loc': LatLng(38.04, -78.48)},
    {'name': 'Gold’s Gym', 'loc': LatLng(38.03, -78.49)},
  ];

  @override
  Widget build(BuildContext context) {
    const center = LatLng(38.037, -78.49);

    return Scaffold(
      appBar: AppBar(title: const Text("Select Gym")),
      body: FlutterMap(
        options: const MapOptions(
          initialCenter: center,
          initialZoom: 13,
        ),
        children: [
          TileLayer(
            urlTemplate:
                "https://tiles.stadiamaps.com/tiles/alidade_smooth/{z}/{x}/{y}.png?api_key=886a9e0f-1322-4670-8415-d4628f15f3e7",
            userAgentPackageName: 'com.max.gymsight',
          ),
          MarkerLayer(
            markers: gyms.map((gym) {
              return Marker(
                point: gym['loc'] as LatLng,
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: Text(gym['name'] as String),
                        content: const Text("Select this gym?"),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text("Cancel"),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context); // close dialog
                              Navigator.pop(context, gym['name']); // return value
                            },
                            child: const Text(
                              "Select",
                              style: TextStyle(color: Colors.deepPurpleAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Icon(
                    Icons.location_on,
                    size: 40,
                    color: Colors.red,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
