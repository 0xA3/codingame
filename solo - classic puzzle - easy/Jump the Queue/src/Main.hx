import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.parseInt;

final leavingStudents:Array<Int> = [];
final queue:Array<Int> = [];


function main() {

	final inputs = readline().split(' ');
	final g = parseInt( inputs[0] );
	final e = parseInt( inputs[1] );
	final groups = [for( i in 0...g ) readline()];
	
	final inputs = readline().split(' ');
	final events = [for( i in 0...e ) parseInt( inputs[i] )];

	final result = process( groups, events );
	print( result );
}

function process( groupLines:Array<String>, events:Array<Int> ) {
	// trace( "friend groups\n" + groupLines.join("\n") );
	// trace( "events " + events.join(" ") );
	final memberGroupIdMap = createMemberGroupIdMap( groupLines );
	
	leavingStudents.splice( 0, leavingStudents.length );
	queue.splice( 0, queue.length );

	for( event in events ) {
		// trace( 'queue $queue  event $event' );
		if( event == -1 ) {
			removeFirstStudent();
			continue;
		}
		
		final studentId = event;
		if( !memberGroupIdMap.exists( studentId ) ) {
			// trace( '$studentId is not in a group' );
			queue.push( studentId );
			continue;
		}
		
		final groupId = memberGroupIdMap[studentId];

		var firstFriendPosition = -1;
		for( i in 0...queue.length ) {
			final queueMember = queue[i];
			if( !memberGroupIdMap.exists( queueMember )) continue;

			final groupOfQueueMember = memberGroupIdMap[queueMember];
			if( groupId == groupOfQueueMember ) {
				// trace( '$event found friend at position ${i} checking for more friends' );
				firstFriendPosition = i;
				break;
			}
		}
		
		if( firstFriendPosition == -1 ) {
			// trace( '$event found no friend in queue, adding $studentId to queue' );
			queue.push( studentId );
			continue;
		}

		if( firstFriendPosition == queue.length - 1 ) {
			// trace( '$event found friend at end of queue, adding $studentId to queue' );
			queue.push( studentId );
			continue;
		}

		var lastFriendPosition = firstFriendPosition;
		for( i in firstFriendPosition + 1...queue.length ) {
			final groupMember = queue[i];
			final queueMemberGroupId = memberGroupIdMap[groupMember];
			if( groupId == queueMemberGroupId ) {
				lastFriendPosition = i;
			}
		}

		// trace( '$event found last friend at position ${lastFriendPosition}, insert $studentId at ${lastFriendPosition + 1}' );
		queue.insert( lastFriendPosition + 1, studentId );
	}
	
	// trace( leavingStudents );
	return leavingStudents.join( "\n" );
}

function removeFirstStudent() {
	if( queue.length == 0 ) {
		// trace( 'queue is empty' );
		return;
	}

	final leavingStudentId = queue.shift();
	// trace( '$leavingStudentId leaves' );
	leavingStudents.push( leavingStudentId );
}

function createMemberGroupIdMap( groupLines:Array<String> ) {
	final groups:Map<Int, Int> = [];
	for( groupId in 0...groupLines.length ) {
		final parts = groupLines[groupId].split(' ').map( s -> parseInt( s ) );
		for( studentId in parts ) {
			groups.set( studentId, groupId );
		}
	}

	return groups;
}
