// import 'package:absence_management/data/models/servant_model.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_bloc/flutter_bloc.dart';

// class ServantsAttendanceScreen extends StatelessWidget {
//   final String classId;

//   const ServantsAttendanceScreen({super.key, required this.classId});

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text("حضور الخدام"),
//       ),
//       body: StreamBuilder<List<ServantModel>>(
//         stream: context.read<ServantCubit>().getServantsStream(classId),
//         builder: (context, snapshot) {
//           if (snapshot.connectionState == ConnectionState.waiting) {
//             return const Center(child: CircularProgressIndicator());
//           } else if (snapshot.hasError) {
//             return Center(child: Text('خطأ: ${snapshot.error}'));
//           } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
//             return const Center(child: Text('لا يوجد خدام.'));
//           }

//           final servants = snapshot.data!;
//           final String todayDate =
//               DateTime.now().toIso8601String().split("T")[0];

//           return ListView.builder(
//             itemCount: servants.length,
//             itemBuilder: (context, index) {
//               final servant = servants[index];

//               return ListTile(
//                 title: Text(servant.name),
//                 subtitle: Text("رقم الهاتف: ${servant.phone}"),
//                 trailing: Checkbox(
//                   value: servant.attendance[todayDate] ?? false,
//                   onChanged: (value) {
//                     servant.attendance[todayDate] = value ?? false;
//                     context
//                         .read<ServantCubit>()
//                         .updateAttendance(classId, servant);
//                   },
//                 ),
//               );
//             },
//           );
//         },
//       ),
//     );
//   }
// }
