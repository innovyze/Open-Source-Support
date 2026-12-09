require 'rexml/document'
require 'date'
include REXML

## =============================================================================
## UI-ImportINTERLISSurveyCCTVFull.rb
##
## Supplementary script - imports a COMPLETE CCTV survey from an INTERLIS
## VSA-KEK XML file, creating both the survey header record and all defect
## details in a single pass.
##
## Unlike UI-ImportINTERLISCCTVSurveyDetails.rb (which requires surveys to
## pre-exist), this script calls net.new_row_object to create each survey
## from scratch, so no manual setup is needed beforehand.
##
## Supported schemas  : VSA_KEK_2020_LV95, VSA_KEK, or any prefix ending
##                      in .KEK.* (matched by suffix, not by full name).
## =============================================================================

## =============================================================================
## Choice-list conversion tables
## INTERLIS VSA-KEK uses German text enum values; IAM stores numeric choice-list
## codes. Each hash maps the INTERLIS XML text -> IAM database value.
## Unmapped values fall back to the raw XML value so no data is silently lost.
## =============================================================================

## Grund (Inspection purpose) -> purpose
GRUND_TO_PURPOSE = {
  'andere'            => '1',
  'Garantieabnahme'   => '2',
  'Neubauabnahme'     => '3',
  'Sanierungsabnahme' => '4',
  'Zustandskontrolle' => '5'
}.freeze

## Erfassungsart (Data capture / inspection method) -> method
## Note: IAM 'method' is sourced from INTERLIS Erfassungsart, not Art.
##       Art is stored in user_text_10 for reference.
ERFASSUNGSART_TO_METHOD = {
  'andere'                       => '1',
  'Begehung'                     => '2',
  'Deformationsmessung'          => '3',
  'Dichtheitspruefung_Abschnitt' => '4',
  'Dichtheitspruefung_Haltung'   => '5',
  'Georadar'                     => '6',
  'Kanalfernsehen'               => '7',
  'unbekannt'                    => '8'
}.freeze

## Witterung (Weather conditions) -> weather
## Converting from INTERLIS text enum eliminates the 12-char field limit risk.
WITTERUNG_TO_WEATHER = {
  'bedeckt_regnerisch' => '1',
  'Nieselregen'        => '2',
  'Regen'              => '3',
  'Schneefall'         => '4',
  'schoen_trocken'     => '5',
  'unbekannt'          => '6'
}.freeze

## Status (Survey status) -> user_text_15
STATUS_TO_IAM = {
  'ausgafuehrt'    => '1',
  'geplant'        => '2',
  'nicht_moeglich' => '3',
  'unbekannt'      => '4'
}.freeze

## Datentraeger.Art (Carrier type) -> user_text_16
DT_ART_TO_IAM = {
  'andere'     => '1',
  'CD'         => '2',
  'Diskette'   => '3',
  'DVD'        => '4',
  'Festplatte' => '5',
  'Server'     => '6',
  'Videoband'  => '7'
}.freeze

## =============================================================================
## VSA-KEK codes where Quantifizierung1 represents a percentage fraction
## (field:percentage). For all other codes Quantifizierung1 is a diameter
## dimension (field:diameter) and Quantifizierung2 is a distance/intrusion
## dimension (field:intrusion).
FULL_QUANTIFIZIERUNG_PERCENTAGE_CODES = %w[
  BAAA BAA8
  BAI BAIAA BAIAB BAIAC BAIAG BAIAZ
  BAJA
  BAKAA BAKAB BAKODA BAKODB BAKOE BAKOEO BAKED BAKEF
  BAKJ BAKJA BAKJB BAKJC
  BBAA BBAB BBAC BBAD BBAE BBAF BBAG BBAH BBAI BBAJ BBAK BBAL BBAM BBAN BBAO BBAP BBAZ
  BBBA BBBB BBBC BBBD BBBE BBBF BBBG BBBH BBBI BBBJ BBBK BBBL BBBM BBBN BBBO BBBP BBBZ
  BCDA BCDB BCDC
].freeze

## Helper: truncate a string value to a maximum character limit and log a
## warning to the console whenever truncation actually occurs.
def truncate_field(value, limit, field_name, survey_id)
  return value if value.nil? || value.length <= limit
  puts "  WARNING: field '#{field_name}' on survey '#{survey_id}' truncated from #{value.length} to #{limit} characters. Original value: '#{value}'"
  value.slice(0, limit)
end

## Helper: parse INTERLIS_1_DATE (YYYYMMDD string) -> Ruby Date, or nil.
def parse_interlis_date(date_str)
  return nil unless date_str && date_str.length == 8
  begin
    Date.new(date_str[0, 4].to_i, date_str[4, 2].to_i, date_str[6, 2].to_i)
  rescue ArgumentError
    nil
  end
end

## Helper: write defect detail rows onto a survey row object.
## Shared by both the header creation path and any future callers.
def write_defect_details(ro, sorted_details)
  joint_codes = ['BAJA', 'BAJB', 'BAJC']
  sorted_details.each do |details|
    puts "    #{details[:tid]}"
    details_row = ro.details
    n = details_row.length
    details_row.length = n + 1
    survey_tid = details[:tid].to_s
    details_row[n].remarks    = details[:anmerkung]                              ## IAM limit: 255 chars; INTERLIS MTEXT*255 - safe.
    details_row[n].cd         = details[:streckenschaden].to_s.gsub('A', 'S').gsub('B', 'F')   ## A->S, B->F continuous defect codes. IAM limit: 3 chars - safe.
    details_row[n].joint      = (details[:verbindung] == 'ja' || joint_codes.include?(details[:kanalschadencode])) ? 'true' : 'false'   ## 'ja' or BAJ codes -> true.
    details_row[n].video_no2  = truncate_field(details[:videozaehlerstand], 12, 'video_no2 (Videozaehlerstand)', survey_tid)  ## IAM limit: 12 chars; INTERLIS TEXT*20.
    details_row[n].distance   = details[:distanz]
    code = details[:kanalschadencode].to_s
    details_row[n].code              = code[0, 3]                                ## First 3 characters only. IAM limit: 12 chars - safe after slice.
    details_row[n].characterisation1 = code[3] if code.length > 3               ## 4th character -> band. IAM limit: 3 chars - safe (1 char).
    details_row[n].characterisation2 = code[4] if code.length > 4               ## 5th character -> material. IAM limit: 3 chars - safe (1 char).
    if FULL_QUANTIFIZIERUNG_PERCENTAGE_CODES.include?(details[:kanalschadencode])
      details_row[n].percentage = details[:quantifizierung1]
    else
      details_row[n].diameter   = details[:quantifizierung1]
      details_row[n].intrusion  = details[:quantifizierung2]
    end
    clock_at = details[:schadenlageanfang] == '12' ? '0' : details[:schadenlageanfang]   ## Normalise 12 -> 0.
    clock_to = details[:schadenlageende]   == '12' ? '0' : details[:schadenlageende]
    clock_to = '12' if clock_at == '0' && clock_to == '0'                                ## Full-circumference correction: 0-0 -> 0-12.
    details_row[n].clock_at   = clock_at
    details_row[n].clock_to   = clock_to
    details_row[n].photo_no   = truncate_field(details[:foto_bezeichnung],  64, 'photo_no (Foto.Bezeichnung)',  survey_tid)  ## IAM limit: 64 chars; INTERLIS TEXT*120.
    details_row[n].video_file = details[:video_bezeichnung]                      ## IAM limit: 255 chars; INTERLIS TEXT*120 - safe.
    details_row[n].characterisation3 = details[:tid]                            ## Original XML TID for traceability. IAM limit: 20 chars; INTERLIS TEXT*20 - safe.
    details_row.write
    ro.video_file_in = details[:video_bezeichnung]
    ro.write
  end
end

## =============================================================================
## XML parsing - extracts all data from the INTERLIS file into globals so the
## main loop below can work cleanly without passing large objects around.
## =============================================================================
def process_xml_full(file_path)

  file    = File.open(file_path)
  xml_doc = Document.new(file)

  ## --- Datentraeger (data carrier) -----------------------------------------
  ## The client confirmed that all Datentraeger records carry the same values;
  ## we read all of them and warn if any differ (quality-control check).
  datentraeger_list = []
  XPath.each(xml_doc, '//*[contains(local-name(), ".KEK.Datentraeger")]') do |node|
    datentraeger_list << {
      art:         XPath.first(node, 'Art')&.text,
      bezeichnung: XPath.first(node, 'Bezeichnung')&.text,
      pfad:        XPath.first(node, 'Pfad')&.text,
      standort:    XPath.first(node, 'Standort')&.text
    }
  end

  primary_dt = datentraeger_list.first || {}

  if datentraeger_list.length > 1
    datentraeger_list.each_with_index do |dt, idx|
      next if idx == 0
      mismatches = []
      mismatches << "Art: '#{dt[:art]}' (expected '#{primary_dt[:art]}')"               if dt[:art]         != primary_dt[:art]
      mismatches << "Bezeichnung: '#{dt[:bezeichnung]}' (expected '#{primary_dt[:bezeichnung]}')" if dt[:bezeichnung] != primary_dt[:bezeichnung]
      unless mismatches.empty?
        puts "WARNING: Datentraeger record #{idx + 1} differs from record 1:"
        mismatches.each { |m| puts "  #{m}" }
      end
    end
  end

  ## --- Survey headers (Untersuchung) ----------------------------------------
  $surveys = {}
  XPath.each(xml_doc, '//*[contains(local-name(), ".KEK.Untersuchung")]') do |node|
    tid = node.attribute('TID')&.value
    next unless tid
    $surveys[tid] = {
      tid:                      tid,
      bezeichnung:              XPath.first(node, 'Bezeichnung')&.text,
      zeitpunkt:                parse_interlis_date(XPath.first(node, 'Zeitpunkt')&.text),
      art:                      XPath.first(node, 'Art')&.text,
      ausfuehrender:            XPath.first(node, 'Ausfuehrender')&.text,
      bemerkung:                XPath.first(node, 'Bemerkung')&.text,
      bis_punkt_bezeichnung:    XPath.first(node, 'bisPunktBezeichnung')&.text,
      von_punkt_bezeichnung:    XPath.first(node, 'vonPunktBezeichnung')&.text,
      erfassungsart:            XPath.first(node, 'Erfassungsart')&.text,
      fahrzeug:                 XPath.first(node, 'Fahrzeug')&.text,
      geraet:                   XPath.first(node, 'Geraet')&.text,
      inspizierte_laenge:       XPath.first(node, 'Inspizierte_Laenge')&.text,
      witterung:                XPath.first(node, 'Witterung')&.text,
      grund:                    XPath.first(node, 'Grund')&.text,
      status:                   XPath.first(node, 'Status')&.text,
      datentraeger_art:         primary_dt[:art],
      datentraeger_bezeichnung: primary_dt[:bezeichnung]
    }
  end

  ## --- File attachments (Datei) ---------------------------------------------
  $foto_bezeichnung_by_objekt  = {}
  $video_bezeichnung_by_objekt = {}
  XPath.each(xml_doc, '//*[contains(local-name(), ".KEK.Datei")]') do |node|
    art         = XPath.first(node, 'Art')&.text
    objekt      = XPath.first(node, 'Objekt')&.text
    bezeichnung = XPath.first(node, 'Bezeichnung')&.text
    next unless objekt && bezeichnung
    if art == 'Foto'
      $foto_bezeichnung_by_objekt[objekt] = bezeichnung
    elsif art == 'digitales_Video'
      $video_bezeichnung_by_objekt[objekt] = bezeichnung
    end
  end

  ## --- Defect observations (Kanalschaden) -----------------------------------
  $result = Hash.new { |hash, key| hash[key] = [] }
  XPath.each(xml_doc, '//*[contains(local-name(), ".KEK.Kanalschaden")]') do |node|
    tid               = node.attribute('TID')&.value
    anmerkung         = XPath.first(node, 'Anmerkung')&.text
    streckenschaden   = XPath.first(node, 'Streckenschaden')&.text
    verbindung        = XPath.first(node, 'Verbindung')&.text
    videozaehlerstand = XPath.first(node, 'Videozaehlerstand')&.text
    letzte_aenderung  = XPath.first(node, 'Letzte_Aenderung')&.text
    distanz           = XPath.first(node, 'Distanz')&.text
    quantifizierung1  = XPath.first(node, 'Quantifizierung1')&.text
    quantifizierung2  = XPath.first(node, 'Quantifizierung2')&.text
    kanalschadencode  = XPath.first(node, 'KanalSchadencode')&.text
    schadenlageanfang = XPath.first(node, 'SchadenlageAnfang')&.text
    schadenlageende   = XPath.first(node, 'SchadenlageEnde')&.text
    ref_value         = XPath.first(node, 'UntersuchungRef')&.attribute('REF')&.value
    foto_bezeichnung  = tid       ? $foto_bezeichnung_by_objekt[tid]       : nil
    video_bezeichnung = ref_value ? $video_bezeichnung_by_objekt[ref_value] : nil

    $result[ref_value] << {
      tid:               tid,
      anmerkung:         anmerkung,
      streckenschaden:   streckenschaden,
      verbindung:        verbindung,
      videozaehlerstand: videozaehlerstand,
      letzte_aenderung:  letzte_aenderung,
      distanz:           distanz,
      quantifizierung1:  quantifizierung1,
      quantifizierung2:  quantifizierung2,
      kanalschadencode:  kanalschadencode,
      schadenlageanfang: schadenlageanfang,
      schadenlageende:   schadenlageende,
      foto_bezeichnung:  foto_bezeichnung,
      video_bezeichnung: video_bezeichnung
    }
  end
end

## =============================================================================
## Main
## =============================================================================
net = WSApplication.current_network

file_path = WSApplication.file_dialog(true, 'xml', 'Select INTERLIS XML CCTV Survey file', nil, false, false)
if file_path.nil?
  WSApplication.message_box("No file selected\nProcess cancelled", 'OK', '!', false)
else

  process_xml_full(file_path)

  total_surveys = $surveys.length
  total_defects = $result.values.sum(&:length)
  puts "Parsed #{total_surveys} survey header(s) and #{total_defects} defect observation(s) from XML."

  ## --- Build a lookup of survey IDs that already exist in the database ------
  ## Done once up-front so the duplicate check inside the loop is O(1).
  existing_surveys = {}
  net.row_objects('cams_cctv_survey').each { |r| existing_surveys[r.id] = r }

  duplicates = $surveys.keys.select { |tid| existing_surveys.key?(tid) }
  dup_count  = duplicates.length

  ## --- Prompt: how to handle duplicate IDs ----------------------------------
  ## Only shown when at least one duplicate exists; otherwise the choice has
  ## no effect and import proceeds automatically.
  if dup_count > 0
    dup_list  = duplicates.first(10).join("\n  ")
    dup_list += "\n  ... (#{dup_count} total)" if dup_count > 10
    dup_response = WSApplication.message_box(
      "#{dup_count} of #{total_surveys} survey ID(s) from the XML already exist in the database:\n" \
      "  #{dup_list}\n\n" \
      "How should these be handled?\n\n" \
      "YES    - Add as new survey with a suffix appended to the ID  (e.g. ID_1)\n" \
      "NO     - Overwrite the existing survey (update header and replace defect details)\n" \
      "CANCEL - Ignore duplicates (skip them, import only new surveys)",
      'YesNoCancel', '?', false
    )
    dup_mode = case dup_response
               when 'Yes'    then :append
               when 'No'     then :overwrite
               when 'Cancel' then :ignore
               end
  else
    dup_mode = :append  ## no duplicates - mode is irrelevant
  end

  skipped_count  = 0
  appended_count = 0

  net.transaction_begin

  $surveys.each do |survey_tid, sd|
    existing_ro = existing_surveys[survey_tid]

    ## --- Resolve the row object and final ID based on duplicate mode --------
    if existing_ro.nil?
      ## No conflict - create a fresh record.
      puts "Creating survey: #{survey_tid}"
      ro        = net.new_row_object('cams_cctv_survey')
      import_id = survey_tid

    elsif dup_mode == :overwrite
      ## Overwrite: reuse the existing row; clear its defect details first.
      puts "Overwriting survey: #{survey_tid}"
      ro = existing_ro
      details_row = ro.details
      details_row.length = 0
      details_row.write
      import_id = survey_tid

    elsif dup_mode == :append
      ## Append a numeric suffix until the ID is unique within both the
      ## database and the current import batch.
      suffix   = 1
      base     = survey_tid.slice(0, 38)  ## leave room for "_N" within 40-char limit
      new_id   = "#{base}_#{suffix}"
      suffix  += 1 and new_id = "#{base}_#{suffix}" while existing_surveys.key?(new_id)
      puts "Adding new survey with appended ID: #{new_id} (original XML ID: #{survey_tid})"
      ro        = net.new_row_object('cams_cctv_survey')
      import_id = new_id
      existing_surveys[new_id] = ro  ## register so intra-batch collisions are also avoided
      appended_count += 1

    else  ## :ignore
      puts "IGNORED: survey '#{survey_tid}' already exists in the database."
      skipped_count += 1
      next
    end

    ## --- Survey header fields -----------------------------------------------
    ## Field limits sourced from the IAM 2027 data schema:
    ## https://help.autodesk.com/view/INFOAMAN/2027/ENU/?guid=GUID-AA9CF370-35C9-4DC7-9C7C-867010C0CC0B
    ro.id                   = import_id                     ## id - IAM limit: 40 chars; resolved above.
    ro.user_text_11         = sd[:bezeichnung]              ## Bezeichnung (survey name/label) - user-defined field.
    ro.when_surveyed        = sd[:zeitpunkt]&.strftime('%d/%m/%Y')  ## Zeitpunkt (YYYYMMDD -> DD/MM/YYYY string) - Date/Time field.
    ro.method               = ERFASSUNGSART_TO_METHOD.fetch(sd[:erfassungsart], sd[:erfassungsart])  ## Erfassungsart -> IAM choice-list code (1-8); falls back to raw value if unmapped.
    ro.camera_operator      = truncate_field(sd[:ausfuehrender], 40, 'camera_operator (Ausfuehrender)', import_id)  ## camera_operator - IAM limit: 40 chars; INTERLIS TEXT*50.
    ro.notes                = sd[:bemerkung]                ## Bemerkung (general remarks) - memo field, no practical limit.
    ro.ds_node_id           = sd[:bis_punkt_bezeichnung]    ## ds_node_id - IAM limit: 40 chars; INTERLIS TEXT*20 - safe.
    ro.us_node_id           = sd[:von_punkt_bezeichnung]    ## us_node_id - IAM limit: 40 chars; INTERLIS TEXT*20 - safe.
    ro.user_text_10         = sd[:art]                      ## Art (inspection type) stored for reference - user-defined field.
    ro.user_text_12         = sd[:fahrzeug]                 ## Fahrzeug (inspection vehicle) - user-defined field.
    ro.user_text_18         = sd[:geraet]                   ## Geraet (camera / equipment) - user-defined field.
    ro.surveyed_length      = sd[:inspizierte_laenge]       ## Inspizierte_Laenge (m) - numeric Double field.
    ro.weather              = WITTERUNG_TO_WEATHER.fetch(sd[:witterung], sd[:witterung])  ## Witterung -> IAM choice-list code (1-6); falls back to raw value if unmapped.
    ro.purpose              = GRUND_TO_PURPOSE.fetch(sd[:grund], sd[:grund])              ## Grund -> IAM choice-list code (1-5); falls back to raw value if unmapped.
    ro.user_text_15         = STATUS_TO_IAM.fetch(sd[:status], sd[:status])               ## Status -> IAM choice-list code (1-4); falls back to raw value if unmapped.
    ro.user_text_16         = DT_ART_TO_IAM.fetch(sd[:datentraeger_art], sd[:datentraeger_art])  ## Datentraeger.Art -> IAM choice-list code (1-7); falls back to raw value if unmapped.
    ro.special_instructions = sd[:datentraeger_bezeichnung] ## Datentraeger.Bezeichnung (carrier label) - user-defined field.
    ro.write

    ## --- Defect details ------------------------------------------------------
    if $result.has_key?(survey_tid)
      defects = $result[survey_tid]
      sorted  = defects.sort_by { |d| [d[:distanz] ? d[:distanz].to_f : Float::INFINITY, d[:videozaehlerstand].to_s] }
      puts "  Adding #{sorted.length} defect(s):"
      write_defect_details(ro, sorted)
    else
      puts "  No defect observations found for this survey."
    end
  end

  net.transaction_commit

  summary = "Import complete. #{total_surveys} survey(s) in XML."
  summary += " #{appended_count} added with appended ID." if appended_count > 0
  summary += " #{skipped_count} ignored (already existed)." if skipped_count > 0
  puts summary

end
