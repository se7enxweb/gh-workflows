<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\InfoCollection;

use eZ\Publish\API\Repository\Exceptions\NotFoundException;
use eZ\Publish\API\Repository\Exceptions\UnauthorizedException;
use Netgen\EzPlatformSiteApi\API\Exceptions\TranslationNotMatchedException;
use Netgen\EzPlatformSiteApi\API\LoadService;
use Netgen\EzPlatformSiteApi\API\Values\Content;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;

/**
 * Loads content whose ID comes from the address of a request. A visitor gets the same answer, "not found", for
 * content that does not exist, that they may not read, that is hidden or that has no translation for the site.
 */
final class ContentLoader
{
    /**
     * @var \Netgen\EzPlatformSiteApi\API\LoadService
     */
    private $loadService;

    /**
     * @var bool
     */
    private $hasForms;

    public function __construct(LoadService $loadService, bool $hasForms)
    {
        $this->loadService = $loadService;
        $this->hasForms = $hasForms;
    }

    /**
     * @throws \Symfony\Component\HttpKernel\Exception\NotFoundHttpException
     */
    public function loadContent(int $contentId): Content
    {
        try {
            $content = $this->loadService->loadContent($contentId);
            $location = $content->mainLocation;
        } catch (NotFoundException | UnauthorizedException | TranslationNotMatchedException $e) {
            throw new NotFoundHttpException('Content not found.', $e);
        }

        if ($location === null || !$content->isVisible || $location->innerLocation->invisible) {
            throw new NotFoundHttpException('Content not found.');
        }

        return $content;
    }

    /**
     * Loads content that collects information. Everything else is not found, so that the addresses of the forms
     * do not show other content.
     *
     * @throws \Symfony\Component\HttpKernel\Exception\NotFoundHttpException
     */
    public function loadForm(int $contentId): Content
    {
        if (!$this->hasForms) {
            throw new NotFoundHttpException('Content not found.');
        }

        $content = $this->loadContent($contentId);

        foreach ($content->contentInfo->innerContentType->getFieldDefinitions() as $fieldDefinition) {
            if ($fieldDefinition->isInfoCollector) {
                return $content;
            }
        }

        throw new NotFoundHttpException('Content not found.');
    }
}
