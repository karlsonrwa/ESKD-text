;============================================================================
;  afn_form.il - builds Allegro form files (.form) from SKILL, one control at a
;  time: header, popups, text, fillins, checklists, group boxes, layer popups.
;  Part of the ktl library (skill/lib); load it through ktl_all.il.
;
;  The AFn_* functions come from Alexander Akulin's addeskd.il (Copyright (C)
;  2012-2020 PCB SOFT, "License: Free use and free modification. No support."),
;  where they sat at the bottom of the file; Akulin's earlier Rus_String.il (2012, PCB
;  technology) has them too. They keep that licence. Moved here unchanged in 2026, with
;  these changes by Karlson_RWA and Claude (Anthropic AI assistant), which are under
;  the MIT licence (SPDX-License-Identifier: MIT; the text is the LICENSE file):
;    - AFn_formGroup, ?fsize / ?unitsX on fillins and checklists (addeskd 3.0);
;    - ?fsize writes FSIZE after the field type line, where Allegro reads it (ktl 1.2);
;    - AFn_formSetLayerFields no longer fails on a class the design does not
;      have: it falls back to the active layer (AFn_resolveLayer, ktl 1.0);
;    - AFn_formIntSlideBar and AFn_formThumbnail taken out: no tool called them
;      (ktl 2.0).
;  Tests: tests/skill/test_form.il.
;============================================================================

/*******************************************/
/***	    FORM SUBROUTINES		 ***/
/*******************************************/
defun( numberToString (n)
  cond(
    (integerp(n), sprintf(nil, "%d", n))
    (numberp(n), sprintf(nil, "%g", n))
    (t, n)
  )
)

defun( AFn_getDesignUnits ()
 let((unitsInfo, units, precision)
  unitsInfo = axlDBGetDesignUnits()
  precision = cadr(unitsInfo)
  units = car(unitsInfo), when(units == "millimeters", units = "mm")
  list(units, precision)
))

defun( AFn_newTempFile (@optional id, name)
 let((tempFolder)
  id = id || "TEMP"
  name = name || gensym("allegroTemp")
  tempFolder = AFn_getTempDir()
  axlDMOpenFile(id, if(tempFolder && isDir(tempFolder), strcat(tempFolder "\\", name), name), "w")
))

defun( AFn_getTempDir ()
  cond(
    (axlGetVariable("TEMP") && !index(axlGetVariable("TEMP"), "~"), axlGetVariable("TEMP"))
    (getTempDir() && !index(getTempDir(), "~"), getTempDir())
    (isDir("c:\\temp"), "c:\\temp")
    (createDir("c:\\temp"), "c:\\temp")
    (t, ".")
  )
)

defun( AFn_formOpenFile (@optional name)
	AFn_newTempFile("FORM", name)
)

defun( AFn_formHeader (port @optional (formWidth 36), (title "My Form"))
  fprintf(port, "FILE_TYPE=FORM_DEFN VERSION=2\nFORM\nFIXED\nPORT %d 10\n", formWidth)
  fprintf(port, "HEADER \"%s\"\n", title)
  fprintf(port, "TILE\n")
)

defun( AFn_formEnd (port), fprintf(port, "ENDTILE\nENDFORM\n"))

; A titled box around a logical block. Per the form BNF a GROUP is not a container - it is just a
; rectangle drawn at FLOC with FSIZE - so the fields inside are positioned independently and the
; box must be emitted BEFORE them (it is background; the fields draw on top).
defun( AFn_formGroup (port, display, x, y, w, h @optional (label ""))
  fprintf(port, "GROUP \"%s\" %s\n\tFLOC %d %d\n\tFSIZE %d %d\nENDGROUP\n", display, label, x, y, w, h)
)

defun( AFn_formPopupDefine (port, popupName @optional (popPairs '("")))
 let((pair, (popPairsStr ""), tdisplay, tdispatch)
  while(popPairs
    pair = car(popPairs), popPairs = cdr(popPairs)
    if(listp(pair) then tdisplay = car(pair), tdispatch = cadr(pair) else tdisplay = tdispatch = pair)
    when(numberp(tdisplay), tdisplay = numberToString(tdisplay))
    when(numberp(tdispatch), tdispatch = numberToString(tdispatch))
    sprintf(popPairsStr, "%s \"%s\" \"%s\"%s", popPairsStr, tdisplay, tdispatch, if(popPairs, ",", ""))
  )
  fprintf(port, "POPUP <%s>%s.\n", popupName, popPairsStr)
))

defun( AFn_formText (port, txt, x, lineNo @key info, fsize, options (label ""))
  info = AFn_formOptionalString("INFO", info)
  fsize = AFn_formSizeString(fsize)
  options = AFn_formOptionsString(options)
  fprintf(port, "TEXT \"%s\" %s\n\tTLOC %d %d\n%s%s%sENDTEXT\n", txt, label, x, lineNo, info, fsize, options)
)

defun( AFn_formPop (port, label, txt, x1, lineNo, enumset @key, title, x2, (titleLabel "") options)
  if(title then x2 = x2 || strlen(title) + x1 - 2, AFn_formText(port, title, x1, lineNo ?label titleLabel) else x2 = x1)
  options = AFn_formOptionsString(options)
  fprintf(port, "FIELD %s\n\tFLOC %d %d\n\tENUMSET %d\n\tPOP \"%s\"\n%sENDFIELD\n", label, x2, lineNo, enumset, txt, options)
)

defun( AFn_formColor (port, label, x, lineNo, w, h)
  fprintf(port, "FIELD %s\n\tFLOC %d %d\n\tCOLOR %d %d\nENDFIELD\n", label, x, lineNo, w, h)
)

; ?fsize - an FSIZE line after the CHECKLIST line. It was meant to reserve a box for the label (a
; radio button re-measures when selected, which clipped "Inward" to "Inwarc"), but in the
; Options pane it rescales the whole pane sideways instead - see ?fsize at AFn_formRealFillin.
; Reserve the room with trailing spaces in the label, as addeskd does.
defun( AFn_formChecklistItem (port, label, x, lineNo, displayTxt @key (radioLabel "") fsize)
  unless(radioLabel == "", radioLabel = strcat(" \"", radioLabel, "\""))
  fsize = AFn_formSizeString(fsize)
  fprintf(port, "FIELD %s\n\tFLOC %d %d\n\tCHECKLIST \"%s\"%s\n%sENDFIELD\n", label, x, lineNo, displayTxt, radioLabel, fsize)
)

; ?fsize  - an FSIZE line for the field. It goes AFTER the field type line: the form BNF shows
;           it before, but Allegro's parser drops it there - "FSIZE line must appear after
;           fieldtype definition; ignored" (measured 2026-09-24, 24.1 and 25.1, fillins and
;           checklists alike). Until ktl 1.2 this builder wrote it before, so no ?fsize ever
;           reached a pane. What it does once it does reach one (Options pane, 25.1, 14.12.2026,
;           screen pixels at 1920x1200): a fillin becomes a box about 65 px tall instead of 20,
;           whatever h is (0, 1 and 2 tried); its width is 180 px for w 16 and 123 px for w 6, 8
;           and 10 alike. A checklist keeps its label and the whole pane rescales sideways
;           instead (w 3 stretched it about 1.6 times, 20 narrowed it). So the panes of these
;           tools pass no ?fsize: a fillin takes its width from its own w argument - 53, 77 and
;           100 px for w 4, 6 and 8, and 106 px for 10, 12 and 24 alike.
; ?unitsX - fixed column for the units text; without it the units land at
;           fillInX+width+2, or +5 when there is a POP, so "mm" and "deg" would not line up.
defun( AFn_formRealFillin (port, label, fillinWidth, fillinLength, x1, lineNo
  @key title, fillInX, (titleLabel ""), minVal, maxVal, value, decimalPlaces, pop, units, unitsX, fsize, options)
  if(title then
    fillInX = fillInX || strlen(title) + x1 - 2
    AFn_formText(port, title, x1, lineNo, ?label titleLabel)
   else fillInX = x1
  )
  fsize = AFn_formSizeString(fsize)
  if(minVal then sprintf(minVal, "\tMIN %L\n", minVal) else minVal = "")
  if(maxVal then sprintf(maxVal, "\tMAX %L\n", maxVal) else maxVal = "")
  if(value then sprintf(value, "\tVALUE %L\n", value) else value = "")
  sprintf(decimalPlaces, "\tDECIMAL %d\n", decimalPlaces || cadr(axlDBGetDesignUnits()))
  pop = AFn_formOptionalString("POP", pop)
  options = AFn_formOptionsString(options)
  fprintf(port, "FIELD %s\n\tFLOC %d %d\n\tREALFILLIN %d %d\n%s%s%s%s%s%s%sENDFIELD\n",
    label, fillInX, lineNo, fillinWidth, fillinLength, fsize, options, minVal, maxVal, value, decimalPlaces, pop)
  when(units
    AFn_formText(port, units, unitsX || (fillInX + fillinWidth + if(pop == "", 2, 5)), lineNo, ?label strcat(label, "Units"))
  )
)

defun( AFn_formStrFillin (port, label, fillinWidth, fillinLength, x1, lineNo
  @key, title, x2, (titleLabel "") pop, fsize, options)
  if(title then x2 = x2 || strlen(title) + x1 - 2, AFn_formText(port, title, x1, lineNo ?label titleLabel) else x2 = x1)
  pop = AFn_formOptionalString("POP", pop)
  fsize = AFn_formSizeString(fsize)
  options = AFn_formOptionsString(options)
  fprintf(port, "FIELD %s\n\tFLOC %d %d\n\tSTRFILLIN %d %d\n%s%s%sENDFIELD\n", label, x2, lineNo, fillinWidth, fillinLength, fsize, options, pop)
)

; Position (1-based) of a class in the class popup, or nil when the design has no such class.
defun( AFn_classIndex (class)
 let((n)
  n = stringp(class) && listnindex(axlGetParam("paramLayerGroup") ->groupMembers, upperCase(class))
  if(integerp(n), n + 1, nil)
))

; (class subclass) to show: the ones asked for, missing parts from the active layer, and
; the active layer altogether when the design has no such class - a stored text or a
; USER SETTINGS default may name a class this design (or this symbol editor) lacks.
defun( AFn_resolveLayer (class, subclass)
 let((activeLayer, activeClass)
  activeLayer = parseString(axlDBControl('activeLayer), "/")
  activeClass = car(activeLayer)
  unless(class, class = activeClass)
  unless(subclass, subclass = cadr(activeLayer))
  unless(AFn_classIndex(class)
    printf("!WARNING - there is no class %L in this design; the active layer %s/%s is used instead.\n"
      class activeClass cadr(activeLayer))
    class = activeClass
    subclass = cadr(activeLayer)
  )
  list(class, subclass)
))

defun( AFn_formSetLayerFields (form, classField, subclassField, subcolourField @optional class, subclass)
 let((layer, n)
  layer = AFn_resolveLayer(class, subclass)
  class = car(layer)
  subclass = cadr(layer)
  n = AFn_classIndex(class)
  when(n, axlFormSetField(form, classField, sprintf(nil, "%d", n)))
  axlBuildSubclassPopup(form, subclassField, class)
  axlFormSetField(form, subclassField, subclass)
  AFn_formSetLayerSubColour(form, subcolourField, strcat(class, "/", subclass))
))

defun( AFn_formLayerSubColour (form, classField, subclassField, subcolourField @optional toggle)
 let((class, subclass, layer)
  class = AFn_formInterpretClassPopField(axlFormGetField(form, classField))
  subclass = axlFormGetField(form, subclassField)
  layer = strcat(class, "/", subclass)
  when(toggle, axlVisibleLayer(layer, !axlIsVisibleLayer(layer)), axlVisibleUpdate(t))
  AFn_formSetLayerSubColour(form, subcolourField, layer)
))

defun( AFn_formInterpretClassPopField (class)
 let((n)
  n = readstring(class)
  when(numberp(n), class = nth(n - 1, axlGetParam("paramLayerGroup") ->groupMembers))
  class
))

defun( AFn_formSetLayerSubColour (form, field, layer)
  axlFormSetField(form, field, if(axlIsLayer(layer) && axlIsVisibleLayer(layer), axlLayerGet(layer) ->color, 'black))
)

/****************************************************************/
/*		Form String creation functions			*/
/****************************************************************/

defun( AFn_formOptionsString (options)
  when(listp(options), options = buildString(options, " "))
  unless(options == "", options = strcat("\tOPTIONS ", options, "\n"))
  options
)

defun( AFn_formSizeString (fsize)
  cond(
    ((fsize == "") || !fsize, "")
    (listp(fsize), sprintf(nil, "\tFSIZE %d %d\n", car(fsize), cadr(fsize)))
    (t, sprintf(nil, "\tFSIZE %s\n", fsize))
  )
)

defun( AFn_formOptionalString (fieldName, value)
  case(value, ("", ""), (nil, ""), (t, sprintf(nil, "\t%s %s\n", fieldName, value)))
)
