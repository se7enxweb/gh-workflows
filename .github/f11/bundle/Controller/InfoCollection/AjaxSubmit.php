<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\Controller\InfoCollection;

use Netgen\Bundle\SiteBundle\Controller\Controller;
use Netgen\Bundle\SiteBundle\InfoCollection\ContentLoader;
use Netgen\Bundle\SiteBundle\InfoCollection\ContentRenderer;
use Symfony\Component\HttpFoundation\Response;

/**
 * Receives a form that the page sends in the background, and returns the form or the thank-you text.
 */
final class AjaxSubmit extends Controller
{
    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\ContentLoader
     */
    private $contentLoader;

    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\ContentRenderer
     */
    private $contentRenderer;

    public function __construct(ContentLoader $contentLoader, ContentRenderer $contentRenderer)
    {
        $this->contentLoader = $contentLoader;
        $this->contentRenderer = $contentRenderer;
    }

    public function __invoke(int $formContentId): Response
    {
        $response = new Response(
            $this->contentRenderer->renderContent($this->contentLoader->loadForm($formContentId), 'payload')
        );

        return $response->setPrivate();
    }
}
