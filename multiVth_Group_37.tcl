proc swap_vt {cellName Vt_type} {
    set cell [get_cells $cellName]
    set ref_name [get_attribute $cell ref_name]
    set original_vt [get_attribute $cell lib_cell.threshold_voltage_group]

    set ref_name_split [split $ref_name "_"]
    set current_vt_id [lindex [split $ref_name "_"] 1]

    if {$original_vt != $Vt_type} {
        set library_name "CORE65LP${Vt_type}"
        if {$Vt_type == "HVT"} {
            set updated_vt_id [string replace $current_vt_id 1 1 H]
        } elseif {$Vt_type == "SVT"} {
            set updated_vt_id [string replace $current_vt_id 1 1 S]
        } elseif {$Vt_type == "LVT"} {
            set updated_vt_id [string replace $current_vt_id 1 1 L]
        } 
        lset ref_name_split 1 $updated_vt_id
        set new_ref_name [join $ref_name_split "_"]
        # puts $new_ref_name
        size_cell $cell "${library_name}/${new_ref_name}"
    }
}

proc multiVth {slackThreshold maxPaths} {
    set thresholds {"HVT" "SVT" "LVT"}
    # it's important to keep this order so that in the end the cells are all LVT

    set cell_list [getCellList [get_cells] $thresholds]
    set initial_delta_list_HVT [getDeltaList $cell_list $thresholds "HVT" "LVT"]
    set initial_delta_list_SVT [getDeltaList $cell_list $thresholds "SVT" "LVT"]
    set delta_list_HVT $initial_delta_list_HVT
    set delta_list_SVT $initial_delta_list_SVT

    # lists of cell names ordered by increasing delta leakage power
    set initialRankingPowerHVT [getCellNamesFromDeltaList [lsort -real -index 1 -increasing $delta_list_HVT ]]
    set initialRankingPowerSVT [getCellNamesFromDeltaList [lsort -real -index 1 -increasing $delta_list_SVT ]]

    set total 100
    # the two "test" partitions -> only half of the cells are considered
    set testArrs { { 13 16 20 25 } { 6 7 8 9 10 11 12 13 } }
    # the two "real" partitions
    set arrs { { 13 16 20 25 33 50 100 } { 6 7 8 9 10 11 12 13 16 20 25 33 50 100 } }

    set leakages { }

    # test using half of the gates
    puts "Running a small test to find out which partition is better..."

    for {set a 0} {$a < 2} {incr a} {

        setAlltoLVT

        set refRankingPowerHVT $initialRankingPowerHVT
        set refRankingPowerSVT $initialRankingPowerSVT

        set HVTSet {}
        set SVTSet {}

        set toBeRemovedHVT { }
        set toBeRemovedSVT { }

        set arr [lindex $testArrs $a]
        for {set p 0} {$p < [llength $arr]} {incr p} {
            set k [lindex $arr $p]

            #consider only the k% elements with highest delta leakage
            #that is: remove the (100-k)% elements with lower delta leakage
            set rankingPowerHVT [lreplace $refRankingPowerHVT 0 [expr {($total - $k) * [llength $refRankingPowerHVT] / $total}]]
            set rankingPowerSVT [lreplace $refRankingPowerSVT 0 [expr {($total - $k) * [llength $refRankingPowerSVT] / $total}]]
            puts "$k / $total -> [llength $rankingPowerHVT] / [llength $refRankingPowerHVT]"

            #remove all the selected elements from the ref list
            set refRankingPowerHVT [getListDifference $rankingPowerHVT $refRankingPowerHVT]
            set refRankingPowerSVT [getListDifference $rankingPowerSVT $refRankingPowerSVT]

            #create a temp ordered delta list containing only the k% elements with highest delta leakage
            set delta_list_HVT [filterDeltaList $initial_delta_list_HVT $rankingPowerHVT]
            set delta_list_SVT [filterDeltaList $initial_delta_list_SVT $rankingPowerSVT]

            set oldLength [llength $delta_list_HVT]
            
            #swap to HVT
                #add column with current cells' slack
                set delta_list_HVT [addSlack $delta_list_HVT]

                #order based on slack
                set newRankingNames [getCellNamesFromDeltaList [binarySearch $delta_list_HVT 2 1 $slackThreshold $maxPaths HVT]]
                set HVTSet [concat $HVTSet [getListDifference $newRankingNames [getCellNamesFromDeltaList $delta_list_HVT]]]
                puts "Size of HVT set: [llength $HVTSet]"

                set toBeRemovedHVT [lappend toBeRemovedHVT [getListDifference $newRankingNames $toBeRemovedHVT]]

                #remove slack added previously
                set delta_list_HVT [removeSlack [filterDeltaList $delta_list_HVT [getCellNamesFromDeltaList $newRankingNames]]]
                set delta_list_SVT [filterDeltaList $delta_list_SVT [getCellNamesFromDeltaList $newRankingNames]]

            #swap to SVT

                #add column with current cells' slack
                set delta_list_SVT [addSlack $delta_list_SVT]

                #order based on slack
                set newRankingNames [getCellNamesFromDeltaList [binarySearch $delta_list_SVT 2 1 $slackThreshold $maxPaths SVT]]
                set SVTSet [concat $SVTSet [getListDifference $newRankingNames [getCellNamesFromDeltaList $delta_list_SVT]]]
                puts "Size of SVT set: [llength $SVTSet]"

                set toBeRemovedSVT [lappend toBeRemovedSVT [getListDifference $newRankingNames $toBeRemovedSVT]]

                #remove slack added previously
                set delta_list_HVT [filterDeltaList $delta_list_HVT [getCellNamesFromDeltaList $newRankingNames]]
                set delta_list_SVT [removeSlack [filterDeltaList $delta_list_SVT [getCellNamesFromDeltaList $newRankingNames]]]
        }

        set leakages [lappend leakages [get_attribute [current_design] leakage_power] ]
    }
    
    # Leakages after running the tests
    puts "7 intervals: [lindex $leakages 0]"
    puts "14 intervals: [lindex $leakages 1]"

    # choose the partition and restart/complete the simulation
    if { [lindex $leakages 0] < [lindex $leakages 1] } {
        # restart using the partition with 7 intervals
        puts "7 intervals wins"
        set refRankingPowerHVT $initialRankingPowerHVT
        set refRankingPowerSVT $initialRankingPowerSVT

        set HVTSet {}
        set SVTSet {}

        set toBeRemovedHVT { }
        set toBeRemovedSVT { }

        setAlltoLVT

        set arr {13 16 20 25 33 50 100}
    } else {
        # complete the execution using the last half of the 14-interval array. No need to restart
        puts "14 intervals wins"
        set arr {16 20 25 33 50 100}  
    }

    for {set p 0} {$p < [llength $arr]} {incr p} {
        set k [lindex $arr $p]

        #consider only the k% elements with highest delta leakage
        #that is: remove the (100-k)% elements with lower delta leakage
        set rankingPowerHVT [lreplace $refRankingPowerHVT 0 [expr {($total - $k) * [llength $refRankingPowerHVT] / $total}]]
        set rankingPowerSVT [lreplace $refRankingPowerSVT 0 [expr {($total - $k) * [llength $refRankingPowerSVT] / $total}]]
        puts "$k / $total -> [llength $rankingPowerHVT] / [llength $refRankingPowerHVT]"

        #remove all the selected elements from the ref list
        set refRankingPowerHVT [getListDifference $rankingPowerHVT $refRankingPowerHVT]
        set refRankingPowerSVT [getListDifference $rankingPowerSVT $refRankingPowerSVT]

        #create a temp ordered delta list containing only the k% elements with highest delta leakage
        set delta_list_HVT [filterDeltaList $initial_delta_list_HVT $rankingPowerHVT]
        set delta_list_SVT [filterDeltaList $initial_delta_list_SVT $rankingPowerSVT]

        set oldLength [llength $delta_list_HVT]
        
        #swap to HVT
            #add column with current cells' slack
            set delta_list_HVT [addSlack $delta_list_HVT]

            #order based on slack and swap the highest number of cells to HVT
            set newRankingNames [getCellNamesFromDeltaList [binarySearch $delta_list_HVT 2 1 $slackThreshold $maxPaths HVT]]
            set HVTSet [concat $HVTSet [getListDifference $newRankingNames [getCellNamesFromDeltaList $delta_list_HVT]]]
            puts "Size of HVT set: [llength $HVTSet]"

            set toBeRemovedHVT [lappend toBeRemovedHVT [getListDifference $newRankingNames $toBeRemovedHVT]]

            #remove slack added previously and swapped cells
            set delta_list_HVT [removeSlack [filterDeltaList $delta_list_HVT [getCellNamesFromDeltaList $newRankingNames]]]
            set delta_list_SVT [filterDeltaList $delta_list_SVT [getCellNamesFromDeltaList $newRankingNames]]

        #swap to SVT

            #add column with current cells' slack
            set delta_list_SVT [addSlack $delta_list_SVT]

            #order based on slack and swap the highest number of cells to SVT
            set newRankingNames [getCellNamesFromDeltaList [binarySearch $delta_list_SVT 2 1 $slackThreshold $maxPaths SVT]]
            set SVTSet [concat $SVTSet [getListDifference $newRankingNames [getCellNamesFromDeltaList $delta_list_SVT]]]
            puts "Size of SVT set: [llength $SVTSet]"

            set toBeRemovedSVT [lappend toBeRemovedSVT [getListDifference $newRankingNames $toBeRemovedSVT]]

            #remove slack added previously and swapped cells
            set delta_list_HVT [filterDeltaList $delta_list_HVT [getCellNamesFromDeltaList $newRankingNames]]
            set delta_list_SVT [removeSlack [filterDeltaList $delta_list_SVT [getCellNamesFromDeltaList $newRankingNames]]]
    }
}

# return list of elements not contained in both lists
proc getListDifference { list1 list2 } {
    set diff {}

    foreach item $list1 {
        if { [lsearch $list2 $item] == -1 } {
            set diff [lappend diff $item]
        }
    }

    foreach item $list2 {
        if { [lsearch $list1 $item] == -1 && [lsearch $diff $item] == -1 } {
            set diff [lappend diff $item]
        }
    }

    return $diff
}


# this procedure returns a list composed of the following elements:
# { cellName leakageHVT leakageSVT leakageLVT }
proc getCellList { cells thresholds } {
    set cell_list {}

    #ordered list of cells
    foreach_in_collection cell $cells {
        lappend cell_list [list [get_attribute $cell full_name]]
    }

    for {set j 0} {$j < [llength $thresholds]} {incr j} {
        #swap cells
        foreach_in_collection cell $cells {
            swap_vt [get_attribute $cell full_name] [lindex $thresholds $j]
        }
        #update power and timing
        update_power
        update_timing -full

        for {set i 0} {$i < [llength $cell_list]} {incr i} {
            set cellName [lindex [lindex $cell_list $i] 0]
            set cell [get_cells $cellName]
            
            set leakagePower [get_attribute $cell leakage_power]

            set value $leakagePower
            #take cell i name
            set oldItem [lindex $cell_list $i]
            #add the correspondent leakage    
            set newItem [lappend oldItem $value]
            #add the item
            set cell_list [lreplace $cell_list $i $i $newItem]
        }
    }
    return $cell_list
}


# this procedure returns a list composed of the following elements
# if th1=HVT th2=LVT -> {cellName deltaLeakageLVT-HVT}
# if th1=HVT th2=SVT -> {cellName deltaLeakageSVT-HVT}
proc getDeltaList { cellList thresholds th1 th2 } {
    
    # +1 because cellList includes also cellName
    set index1 [expr {[ lsearch $thresholds $th1 ] + 1} ]
    set index2 [expr {[ lsearch $thresholds $th2 ] + 1} ]

    # build the delta list
    set newCellList {}
    
    foreach item $cellList {
        set innerList {}
        #append name
        set innerList [lappend innerList [ lindex $item 0 ] ]
        #append difference of leakage power
        set innerList [lappend innerList [expr {[lindex $item $index2] - [lindex $item $index1]}] ]
        
        set newCellList [lappend newCellList $innerList]
    }
    return $newCellList
}

# this procedure returns every element of deltaList whose cellName is contained in list cellNames
proc filterDeltaList { deltaList cellNames } {
    #the first field of each element must be the cellName

    set newDeltaList {}
    foreach item $deltaList {
        if { [lsearch $cellNames [lindex $item 0]] != -1 } {
            #if cellName is in the list of cellNames
            set newDeltaList [lappend newDeltaList $item]
        }
    }
    return $newDeltaList
}

# add a column containing the slack of every cell
proc addSlack { deltaList } {
    update_timing -full
    #add the slack field to the deltaList
    set newDeltaList {}
    foreach item $deltaList {
        set cell [get_cells [lindex $item 0]]
        set critical_path [get_timing_path -through $cell]
        set slack [get_attribute $critical_path slack]

        set subList [lappend item $slack]
        set newDeltaList [lappend newDeltaList $subList]
    }
    return $newDeltaList
}

# remove the slack column
proc removeSlack { deltaList } {
    set newList {}
    foreach item $deltaList {
        #remove last field
        set newSubList [lreplace $item [expr {[llength $item] -1 }] [expr {[llength $item] -1 }] ]
        set newList [lappend newList $newSubList]
    }
    return $newList
}

# swap the highest possible number of cells without violating the constraints
proc binarySearch { cell_list indexArgument isDecreasing slackThreshold maxPaths setTo } {

    if {$isDecreasing == 1} {
        set ordered_cell_list [lsort -real -index $indexArgument -decreasing $cell_list]
    } else {
        set ordered_cell_list [lsort -real -index $indexArgument -increasing $cell_list]
    }

    # start a iterative procedure with Voltage threshold type equal to HVT:
    set Vt_type $setTo
    set end 0
    set L 0
    set R [expr {[llength $ordered_cell_list] - 1}]
    set M [expr {($L + $R) / 2}]
    set iteration 0
    # 	3.1 divide the list in two halves (M=(L+R)/2, where L is the left extreme and R is the right extreme)
    while { $end == 0 } {

        # modify first half (from L to M)
        for {set i $L} {$i < $M} {incr i} {
            swap_vt [lindex [lindex $ordered_cell_list $i] 0] $Vt_type
        }
        # check that the C1,C2,C3 are met:
        update_timing -full
        set valid 1
        # slack > 0
        set wrt_slack [get_attribute [get_timing_paths] slack]
        if {$wrt_slack < 0} {
            set valid 0
        } 
        # n_path_slack_lt_slackThreshold < maxPaths
        set endpoints [add_to_collection [all_outputs] [all_registers -data_pins]]
        foreach_in_collection endpoint $endpoints {
            set paths [get_timing_paths -to $endpoint -nworst $maxPaths -slack_lesser_than $slackThreshold]

            set num_paths [sizeof_collection $paths]
            set endpoint_name [get_object_name $endpoint]
            
            if {$num_paths >= $maxPaths} {
                set valid 0
                break;
            } 
        }

        puts "iteration $iteration\t worst slack= $wrt_slack\t num_violating_paths=$num_paths"

        # if they are met: modify first half of second half (L=M, R=R)
        if {$valid == 1} {
            set L $M
        # if they are not met: modify first half of first half (L=L, R=M, M=(L+R)/2)
        } else {
            for {set i $L} {$i < $M} {incr i} {
                swap_vt [lindex [lindex $ordered_cell_list $i] 0] LVT
            }
            set R $M
        }
        #  M=(L+R)/2
        set M [expr {($L + $R)/2}]

        # check L and R:

        # if L>=R: change Vt_type to SVT and go back to 3.1, or terminate
        if {$L >= [expr {$R - 1}]} {
            set end 1
        } 

        # if L<R: repeat
        set iteration [expr {$iteration + 1}]
    }

    # cells from 0 to L-1 were removed 
    set cell_list [lreplace $ordered_cell_list 0 [expr {$L - 1}]]
    # return cells not optimized yet
    return $cell_list
}

proc getCellNamesFromDeltaList { deltaList } {
    set cellNames {}

    foreach item $deltaList {
        set cellNames [lappend cellNames [lindex $item 0]]
    }

    return $cellNames
}

proc setAlltoLVT {} {
    set cells [get_cells]
    foreach_in_collection cell $cells {
        swap_vt [get_attribute $cell full_name] LVT
    }
}