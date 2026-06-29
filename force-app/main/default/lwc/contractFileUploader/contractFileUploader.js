import { api, LightningElement, track } from 'lwc';
import renameUploadedFiles from '@salesforce/apex/ContractFileUploadController.renameUploadedFiles';
import { FlowAttributeChangeEvent } from 'lightning/flowSupport';
import { NavigationMixin } from 'lightning/navigation';

export default class ContractFileUploader extends NavigationMixin(LightningElement) {
    @api recordId;
    @api label = 'Upload File';
    @api titlePrefix = 'Contract';
    @api required = false;
    @api allowMultiple = false;
    @api acceptedFormatsInput = '';
    @api contentDocumentIds = '';
    @api contentVersionIds = '';
    @api uploadedFileNames = '';

    @track files = [];

    get acceptedFormats() {
        const formats = this.normalizedAcceptedFormats;
        return formats.length ? formats : undefined;
    }

    get hasFiles() {
        return this.files.length > 0;
    }

    get normalizedAcceptedFormats() {
        if (!this.acceptedFormatsInput) {
            return [];
        }

        return this.acceptedFormatsInput
            .split(',')
            .map((format) => format.trim())
            .filter(Boolean);
    }

    async handleUploadFinished(event) {
        const uploadedFiles = event.detail.files || [];
        const filesByDocumentId = new Map(
            this.files.map((file) => [file.documentId, file])
        );

        uploadedFiles.forEach((file) => {
            filesByDocumentId.set(file.documentId, {
                name: file.name,
                documentId: file.documentId,
                contentVersionId: file.contentVersionId,
                statusText: 'Ready for review'
            });
        });

        this.files = Array.from(filesByDocumentId.values());
        this.syncFlowOutputs();

        if (!uploadedFiles.length) {
            return;
        }

        try {
            const newContentDocumentIds = uploadedFiles
                .map((file) => file.documentId)
                .filter(Boolean)
                .join(',');
            const renamedDocumentIds = new Set(
                newContentDocumentIds.split(',').filter(Boolean)
            );

            await renameUploadedFiles({
                contentDocumentIds: newContentDocumentIds,
                titlePrefix: this.titlePrefix
            });

            this.files = this.files.map((file) => {
                if (!renamedDocumentIds.has(file.documentId)) {
                    return file;
                }

                return {
                    ...file,
                    name: this.prefixedTitle(file.name),
                    statusText: 'Ready for review'
                };
            });
            this.syncFlowOutputs();
        } catch (error) {
            this.files = this.files.map((file) => {
                if (!uploadedFiles.some((uploadedFile) => uploadedFile.documentId === file.documentId)) {
                    return file;
                }

                return {
                    ...file,
                    statusText: this.getErrorMessage(error)
                };
            });
        }
    }

    previewFile(event) {
        const contentDocumentId = event.currentTarget.dataset.id;

        if (!contentDocumentId) {
            return;
        }

        this[NavigationMixin.Navigate]({
            type: 'standard__namedPage',
            attributes: {
                pageName: 'filePreview'
            },
            state: {
                recordIds: contentDocumentId
            }
        });
    }

    syncFlowOutputs() {
        this.contentDocumentIds = this.files
            .map((file) => file.documentId)
            .filter(Boolean)
            .join(',');
        this.contentVersionIds = this.files
            .map((file) => file.contentVersionId)
            .filter(Boolean)
            .join(',');
        this.uploadedFileNames = this.files
            .map((file) => file.name)
            .filter(Boolean)
            .join(',');

        this.dispatchFlowValueChange('contentDocumentIds', this.contentDocumentIds);
        this.dispatchFlowValueChange('contentVersionIds', this.contentVersionIds);
        this.dispatchFlowValueChange('uploadedFileNames', this.uploadedFileNames);
    }

    dispatchFlowValueChange(attributeName, attributeValue) {
        this.dispatchEvent(
            new FlowAttributeChangeEvent(attributeName, attributeValue)
        );
    }

    prefixedTitle(fileName) {
        const prefix = this.titlePrefix || 'Contract';
        const prefixWithSeparator = `${prefix}-`;

        if (!fileName || fileName.toLowerCase().startsWith(prefixWithSeparator.toLowerCase())) {
            return fileName;
        }

        return `${prefixWithSeparator}${fileName}`;
    }

    getErrorMessage(error) {
        return error?.body?.message || error?.message || 'Could not rename file';
    }

    @api
    validate() {
        if (this.required && !this.hasFiles) {
            return {
                isValid: false,
                errorMessage: 'Upload at least one file before continuing.'
            };
        }

        return { isValid: true };
    }
}