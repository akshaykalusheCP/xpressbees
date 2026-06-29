import { LightningElement, api, wire,track } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getFileid from '@salesforce/apex/ProposalController.getfileId';
export default class proposalFiles extends NavigationMixin(LightningElement) {
 @api recordId;
 @track fileId;
 @track filesList =[];
 @wire(getFileid, { requestId: '$recordId' })
    wiredFiles({ error, data }) {
        if (data) {
             this.filesList = Object.keys(data).map(item=>({ "label": data[item].Title,
            "value": data[item].ContentDocumentId,
            "FileExtension": data[item].FileExtension,
            "CreatedDate": new Date(data[item].CreatedDate).toLocaleDateString(),
            "ContentSize": data[item].ContentSize
              }))
        } else if (error) {
            console.log("Error");
            
        }
    }
    
     previewHandler(event){
         const contentDocumentId = event.target.dataset.id;
        this[NavigationMixin.Navigate]({ 
            type:'standard__namedPage',
            attributes:{ 
                pageName:'filePreview'
            },
            state:{ 
                recordIds: contentDocumentId
            }
        })
    }

}