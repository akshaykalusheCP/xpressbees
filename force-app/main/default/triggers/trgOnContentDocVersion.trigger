trigger trgOnContentDocVersion on ContentVersion (after insert) {
	if(trigger.isAfter){
        if(trigger.isInsert){
            system.debug('hello in version');
            triggerContentVersionHandler.MapContentWithParent(trigger.new);
        }
    }
}