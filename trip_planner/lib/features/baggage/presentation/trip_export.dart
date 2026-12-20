import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../../services/database_service.dart';

/// Share an itinerary alone, or build a private offline file with local attachments.
Future<bool> exportJourney(DatabaseService db, String id, {required bool private}) async {
  final rows=await db.getAllTrips();
  final trip=rows.firstWhere((r)=>r['id']==id);
  final route=[trip,...rows.where((r)=>r['id']==trip['returnTripId'])];
  final out=StringBuffer('<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><style>body{font:18px system-ui;max-width:760px;margin:6%;color:#184339}img{max-width:100%}a{display:block;padding:12px}</style>');
  String esc(Object? s)=>const HtmlEscape().convert(s?.toString()??'');
  var bytes=0;
  for(final row in route){
    final when=DateTime.fromMillisecondsSinceEpoch(row['start'] as int);
    out.write('<h2>'+esc(row['origin'])+' → '+esc(row['destination'])+'</h2><p>'+esc(when)+'</p>');
    if(!private)continue;
    for(final item in await db.getBaggageForTrip(row['id'] as String)){
      out.write('<p>'+(item['checked']==1?'✓ ':'□ ')+esc(item['name'])+'</p>');
    }
    final paths=jsonDecode(row['attachmentPaths'] as String? ?? '[]') as List;
    for(final path in paths.whereType<String>()){
      final file=File(path);
      final ext=path.split('.').last.toLowerCase();
      final mime=const {'pdf':'application/pdf','png':'image/png','jpg':'image/jpeg','jpeg':'image/jpeg'}[ext];
      if(mime==null || !await file.exists()){out.write('<p>Attachment unavailable · '+esc(file.uri.pathSegments.last)+'</p>');continue;}
      bytes+=await file.length();
      if(bytes>25000000)throw StateError('Attachments exceed 25 MB');
      final uri='data:'+mime+';base64,'+base64Encode(await file.readAsBytes());
      out.write('<a download="ticket.'+ext+'" href="'+uri+'">'+esc(file.uri.pathSegments.last)+'</a>');
      if(ext!='pdf')out.write('<img alt="Ticket" src="'+uri+'">');
    }
    if(row['ticketUrl']!=null)out.write('<p>Online ticket URLs are not copied. Attach a PDF or image for offline use.</p>');
  }
  final data=Uint8List.fromList(utf8.encode(out.toString()));
  final path=await FilePicker.platform.saveFile(fileName:private?'private-trip.html':'itinerary.html',bytes:data);
  if(path==null)return false;
  if(!Platform.isIOS&&!Platform.isAndroid)await File(path).writeAsBytes(data);
  return true;
}
