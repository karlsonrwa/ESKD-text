;============================================================================
;  ktl_core.il - general helpers for Allegro SKILL tools.
;  Part of the ktl library (skill/lib); load it through ktl_all.il.
;
;  Written in 2026 by Karlson_RWA and Claude (Anthropic AI assistant).
;  SPDX-License-Identifier: MIT - the licence text is the LICENSE file of the repository.
;
;  Nothing here knows about ESKD text. ESKD TEXT (addeskd.il) is the tool that
;  uses it; since 2.0 it holds only what that tool calls, and since 3.0 nothing
;  Allegro or SKILL already has (axlGeoRotatePt, atan2, acos, axlPI, axlDistance,
;  axlGeoGetBBox are called directly). Each helper says what it answers and what
;  it was measured against. Tests: tests/skill/test_core.il.
;
;  Groups:
;      versions ....... ktlVersionAtLeast ktlRequire ktlCheckAllegro ktlBanner
;      menus .......... ktlMenuFound ktlMenuInsertOnce ktlMenuTrigger
;      groups ......... ktlGroupFind ktlGroupFreeName ktlGroupCreate
;                       ktlGroupDelete ktlGroupClear ktlCreatePath
;      properties ..... ktlPropEnsureString ktlPropSet ktlPropGet
;      geometry ....... ktlPtSegDist ktlSegDist
;============================================================================

;============================================================================ versions
; "1.10" -> (1 10). Anything that is not a number counts as 0.
procedure( ktlVersionParts( t_version)
	foreach( mapcar s parseString( if( stringp( t_version) t_version "0") ".")
		let( (n)
			n = atoi( s)
			if( integerp( n) n 0)
		)
	)
)

; t when t_have is t_need or newer, part by part: "1.10" is newer than "1.9".
procedure( ktlVersionAtLeast( t_have t_need)
	prog( (a b x y)
		a = ktlVersionParts( t_have)
		b = ktlVersionParts( t_need)
		while( a || b
			x = if( a car( a) 0)
			y = if( b car( b) 0)
			when( x > y  return( t))
			when( x < y  return( nil))
			a = cdr( a)
			b = cdr( b)
		)
		return( t)
	)
)

; A tool calls this before it starts: nil (and a message naming the tool) when the
; library in memory is older than the tool needs - the usual cause is a tool copied
; into the install without its lib folder.
procedure( ktlRequire( t_tool t_need)
	if( boundp( 'KTL_Version) && ktlVersionAtLeast( KTL_Version t_need)
	then t
	else
		printf( "!ERROR - %s needs the ktl library %s or newer, but %L is loaded.\n"
			t_tool t_need if( boundp( 'KTL_Version) KTL_Version "none")
		)
		printf( "         Copy the whole skill folder, lib\\ included, and load the tool again.\n")
		nil
	)
)

; One line on load when this Allegro is not one the tool was tested in. The list
; holds numbers, as axlVersion( 'version) returns them (24.1, 25.1).
procedure( ktlCheckAllegro( t_tool l_tested)
	let( (v)
		v = axlVersion( 'version)
		if( exists( x l_tested numberp( v) && (abs( v - x) < 0.001))
		then t
		else
			printf( "!WARNING - %s was tested in Allegro %s; this is %L.\n" t_tool
				buildString( foreach( mapcar x l_tested sprintf( nil "%g" x)) ", ") v)
			nil
		)
	)
)

procedure( ktlBanner( t_tool t_version)
	printf( "\n*** %s  -  version %s  -  loaded ***\n\n" t_tool t_version)
	t
)

;============================================================================ menus
; Is a menu item already there? By its command, which is what axlUIMenuFind's
; second argument means per the docs, and then by the label it shows, which needs
; the 'displayText option. Either lookup may raise when there is no menu (-nograph).
procedure( ktlMenuFound( t_command t_label)
	let( (found)
		found = nil
		errset( found = axlUIMenuFind( nil t_command))
		unless( found
			errset( found = axlUIMenuFind( nil t_label 'displayText))
		)
		found && t
	)
)

; Insert items - a list of (label command) - just above the item that runs
; t_anchor (a stock command such as "add text"), unless the first of them is
; already in the menu: loading a tool twice must not add its items twice.
; With g_separator a separator goes first. Returns t when it inserted.
procedure( ktlMenuInsertOnce( t_anchor l_items @optional (g_separator nil))
	prog( (q)
		when( ktlMenuFound( cadr( car( l_items)) car( car( l_items)))  return( nil))
		q = nil
		errset( q = axlUIMenuFind( nil t_anchor))
		unless( q  return( nil))
		when( g_separator  axlUIMenuInsert( q 'separator))
		foreach( it l_items
			axlUIMenuInsert( q car( it) cadr( it))
		)
		return( t)
	)
)

; Register a 'menu trigger so the items come back after a menu reload. The old
; registration goes first: axlTriggerSet warns "already registered" otherwise.
procedure( ktlMenuTrigger( s_function)
	errset( axlTriggerClear( 'menu s_function))
	axlTriggerSet( 'menu s_function)
)

;============================================================================ groups
; The group of that name (any case), or nil - asked of the database each time, through
; axlSelectByName, which does see a group created a moment ago. The design's own list,
; axlDBGetDesign()->groups, once read, does not show groups created later in the same
; transaction (measured in 24.1 and 25.1: read, create LMARK1, read again - still
; missing). axlSelectByName also SELECTS what it finds, so the select set is put back
; as it was. axlDBFindByName, which selects nothing, is documented for nets, refdes and
; padstacks only, and for 'group it answers nil, even for a group just made (measured
; 15.12.2026 in 24.1 and 25.1).
procedure( ktlGroupFind( t_name)
	let( (old r)
		old = axlGetSelSet()
		r = car( errset( axlSelectByName( "GROUP" t_name)))
		axlClearSelSet()
		when( old  axlAddSelectObject( old))
		car( r)
	)
)

; The first free "<prefix><N>", N = 1, 2, ... A name already in use makes
; axlDBCreateGroup fail (SPMHDB-246) and the objects stay ungrouped. The name is asked
; of the database for every candidate: the design's group list goes stale inside a
; transaction, and a counter (ESKD up to 3.1) only hides that for groups made by the
; same session.
procedure( ktlGroupFreeName( t_prefix)
	prog( (nm)
		for( i 1 100000
			nm = sprintf( nil "%s%d" t_prefix i)
			unless( ktlGroupFind( nm)  return( nm))
		)
		return( strcat( t_prefix "_" symbolToString( gensym())))
	)
)

; A new empty generic group under a free name, or nil with a warning.
procedure( ktlGroupCreate( t_prefix)
	let( (nm grp)
		nm = ktlGroupFreeName( t_prefix)
		grp = axlDBCreateGroup( nm "generic" nil)
		unless( grp
			printf( "!WARNING - could not create group '%s'.\n" nm)
		)
		grp
	)
)

; Delete a group's members and disband it. Each step under errset: half a group
; is still worth cleaning up.
procedure( ktlGroupDelete( o_group)
	when( o_group
		errset( axlDeleteObject( o_group->groupMembers))
		errset( axlDBDisbandGroup( o_group))
	)
	t
)

; Delete a group's members but keep the group - its name and its properties stay.
procedure( ktlGroupClear( o_group)
	when( o_group && o_group->groupMembers
		errset( axlDeleteObject( o_group->groupMembers))
	)
	t
)

; Create one path on a layer and add what was made to a group (nil = no group).
; Returns the list of new objects, or nil when Allegro refused the path. At the edge of
; the design extents axlDBCreatePath refuses; the copper may touch the edge, not cross it
; (measured in 25.1, extents from 0,0: a line starting at x 0.1 is made with a width of
; 0.2 and refused with 0.3). Allegro prints lines of its own for what it refused: in the
; window one "ERROR(SPMHA1-68): Line segments are outside of the extents." per path (seen
; in 25.1); without a window "E- (SPMHA1-68)" for lines and "E- (SPMHA1-66): Arc segment
; is outside of the extents." for arcs, but not one for each refused path (measured in
; 24.1 and 25.1 on the same procedure in the LayerMarker repository). ktl 1.4; 1.4 said
; that without a window there were no such lines.
procedure( ktlCreatePath( r_path t_layer o_group)
	let( (r)
		r = axlDBCreatePath( r_path t_layer 'line)
		when( r && car( r) && o_group
			axlDBAddGroupObjects( o_group car( r))
		)
		r && car( r)
	)
)

;============================================================================ properties
; A STRING property attachable to any object (objects = t), declared once. hidden
; = t keeps it out of Show Element. axlDBAddProp silently ignores a name the
; dictionary does not have, which is why this comes first.
procedure( ktlPropEnsureString( t_name @optional (g_hidden t))
	unless( axlDBGetPropDictEntry( t_name)
		axlDBCreatePropDictEntry( t_name "STRING" t nil "" g_hidden)
	)
	axlDBGetPropDictEntry( t_name)
)

procedure( ktlPropSet( o_dbid t_name t_value)
	ktlPropEnsureString( t_name)
	(axlDBAddProp( list( o_dbid) list( t_name t_value)) && t)
)

; axlDBGetProperties answers ((NAME value) ...) with the names as upper-case symbols,
; asked of the database each time. o_dbid->prop->NAME is no substitute: it keeps what
; it read first (measured 15.12.2026 in 24.1 and 25.1, inside a transaction: a value
; changed after the first ->prop read still reads old; a property added after ->prop
; read nil still reads nil), and ESKD TEXT rewrites ESKDDATA every time a text is edited.
procedure( ktlPropGet( o_dbid t_name)
	let( (props)
		props = car( errset( axlDBGetProperties( o_dbid)))
		cadr( assoc( stringToSymbol( upperCase( t_name)) props))
	)
)

;============================================================================ geometry
; Neither Allegro nor SKILL has a distance to a segment: axlDistance is from point to
; point (and gives sqrt( dx*dx + dy*dy) to the bit - measured 15.12.2026 in 24.1 and 25.1
; on 400 000 pairs).
; Distance from point p to segment a-b.
procedure( ktlPtSegDist( p a b)
	let( (dx dy L2 tt qx qy)
		dx = car( b) - car( a)
		dy = cadr( b) - cadr( a)
		L2 = dx*dx + dy*dy
		tt = 0.0
		when( L2 > 1e-12
			tt = ((car( p) - car( a))*dx + (cadr( p) - cadr( a))*dy)/L2
			when( tt < 0.0  tt = 0.0)
			when( tt > 1.0  tt = 1.0)
		)
		qx = car( a) + tt*dx
		qy = cadr( a) + tt*dy
		axlDistance( p qx:qy)
	)
)

; Twice the signed area of the triangle a b c: which side of a-b the point c is on.
procedure( ktlCross( a b c)
	(car( b) - car( a))*(cadr( c) - cadr( a)) - (cadr( b) - cadr( a))*(car( c) - car( a))
)

; Distance between segments p-q and r-s. Segments that cross are 0 apart - the
; four end-to-segment distances alone would say otherwise (ESKD 3.1's version
; returned 1.414 for an X of two 2.83-long segments).
procedure( ktlSegDist( p q r s)
	let( (d1 d2 d3 d4)
		d1 = ktlCross( p q r)
		d2 = ktlCross( p q s)
		d3 = ktlCross( r s p)
		d4 = ktlCross( r s q)
		if( ((d1 > 0.0 && d2 < 0.0) || (d1 < 0.0 && d2 > 0.0))
			&& ((d3 > 0.0 && d4 < 0.0) || (d3 < 0.0 && d4 > 0.0))
		then 0.0
		else min( min( ktlPtSegDist( p r s) ktlPtSegDist( q r s))
				  min( ktlPtSegDist( r p q) ktlPtSegDist( s p q)))
		)
	)
)
